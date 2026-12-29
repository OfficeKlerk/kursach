import APIClient
import Domain
@testable import FeatureAuth
import Foundation
@testable import Networking
import Testing

@MainActor
struct AuthFlowTests {
    @Test func registrationRequiresConsentAndVerifiesOnlySixAsciiDigits() async throws {
        let server = StubServer { request in
            switch request.url?.lastPathComponent {
            case "register":
                let fields = try request.json()
                #expect(fields["email"] as? String == "a@example.org")
                #expect(fields["consent"] as? Bool == true)
                #expect(fields["consentVersion"] as? String == "v1")
                return StubReply(204)
            case "verify":
                let code = try request.json()["code"] as? String
                return code == "012345" ? .login : StubReply(400, #"{"code":"invalid_code"}"#)
            case "resend":
                return StubReply(204)
            default:
                return StubReply(404)
            }
        }
        let model = AccessModel(service: try server.client())
        model.show(.about)
        model.show(.registration)
        model.name = "  Артём  "
        model.email = " a@example.org "
        model.password = "GoodPass8"
        model.confirmation = model.password
        #expect(!model.canSubmit)
        _ = await model.submit()
        #expect(await server.requests.isEmpty)
        model.consent = true
        _ = await model.submit()
        #expect(model.route == .confirmEmail)
        #expect(model.password.isEmpty && model.confirmation.isEmpty)
        model.code = "１２３４５６"
        #expect(!model.canSubmit)
        model.code = "999999"
        _ = await model.submit()
        #expect(model.error != nil)
        #expect(model.route == .confirmEmail)
        await model.resend()
        #expect(await server.requests.count == 2)
        await model.resend(now: model.resendAfter)
        #expect(model.code.isEmpty && model.error == nil)
        #expect(await server.requests.last?.url?.path == "/api/v1/auth/email/resend")
        model.code = "012345"
        let profile = await model.submit()
        #expect(profile?.emailVerified == true)
        #expect(profile?.displayName == "Артём")
    }

    @Test func recoveryUsesResetCodeOnceAndReturnsToLogin() async throws {
        let server = StubServer { request in
            switch request.url?.lastPathComponent {
            case "forgot":
                return StubReply(204)
            case "verify-code":
                return StubReply(200, #"{"resetToken":"valid-ticket"}"#)
            case "reset":
                let body = try request.json()
                #expect(body["resetToken"] as? String == "valid-ticket")
                #expect(body["newPassword"] as? String == "NewPassword")
                return StubReply(204)
            default:
                return StubReply(404)
            }
        }
        let model = AccessModel(service: try server.client())
        model.show(.signIn)
        model.email = "a@example.org"
        model.password = "Forgotten"
        model.show(.passwordRecovery)
        #expect(model.password.isEmpty)
        _ = await model.submit()
        #expect(model.route == .resetCode)
        await model.resend(now: model.resendAfter)
        let calls = await server.requests.map { $0.url?.lastPathComponent }
        #expect(calls == ["forgot", "forgot"])
        model.code = "000041"
        _ = await model.submit()
        #expect(model.route == .newPassword)
        #expect(model.code.isEmpty)
        model.password = "NewPassword"
        model.confirmation = "DoesNotMatch"
        #expect(!model.canSubmit)
        model.confirmation = model.password
        _ = await model.submit()
        #expect(model.route == .signIn)
        #expect(model.notice != nil)
        #expect(model.password.isEmpty && model.confirmation.isEmpty)
        model.password = "NewPassword"
        let profile = await model.submit()
        #expect(profile?.email == "a@example.org")
    }

    @Test func navigationDiscardsSecretsAndRejectsMalformedMail() throws {
        let server = StubServer { _ in StubReply(500) }
        let model = AccessModel(service: try server.client())
        model.show(.about)
        model.show(.registration)
        model.show(.signIn)
        model.password = "12345678"
        for address in ["a@b", "a@b.", "a@@b.net", "x yz@example.org", "@example.org"] {
            model.email = address
            #expect(!model.canSubmit)
        }
        model.email = "a+buddy@example.org"
        #expect(model.canSubmit)
        model.back()
        #expect(model.route == .about)
        #expect(model.password.isEmpty && model.email.isEmpty)
        model.back()
        #expect(model.route == .welcome)
    }
}

extension AuthFlowTests {
    @Test(arguments: [true, false])
    func retryProfileDoesNotResubmitCredentials(registering: Bool) async throws {
        let server = ProfileRetryServer(replies: [StubReply(503), StubReply(502), .profile])
        let model = AccessModel(service: try server.client())
        model.show(registering ? .registration : .signIn)
        model.email = "a@example.org"
        model.password = "GoodPass8"
        if registering {
            model.name = "  Артём  "
            model.confirmation = model.password
            model.consent = true
            _ = await model.submit()
            model.code = "000123"
        }
        let first = await model.submit()
        #expect(first == nil)
        #expect(model.route == .resumeProfile)
        #expect(model.error == BuddyError.profileUnavailable.localizedDescription)
        #expect(model.password.isEmpty && model.code.isEmpty)
        #expect(model.canSubmit)
        model.back()
        await model.resend(now: model.resendAfter)
        #expect(model.route == .resumeProfile)
        let second = await model.submit()
        #expect(second == nil)
        #expect(model.route == .resumeProfile)
        #expect(model.error != nil)
        let profile = await model.submit()
        #expect(profile?.emailVerified == true)
        #expect(profile?.displayName == (registering ? "Артём" : ""))
        let auth = registering ? ["register", "verify"] : ["login"]
        #expect(await server.paths == auth + ["me", "me", "me"])
    }

    @Test(arguments: [true, false])
    func leavePendingProfileWhenSessionEnds(expired: Bool) async throws {
        let server = ProfileRetryServer(replies: [StubReply(503), StubReply(401)])
        let store = TestSessionStore()
        let model = AccessModel(service: try server.client(store: store))
        model.show(.signIn)
        model.email = "a@example.org"
        model.password = "GoodPass8"
        _ = await model.submit()
        #expect(model.route == .resumeProfile)
        if expired {
            _ = await model.submit()
            #expect(model.error == BuddyError.unauthorized.localizedDescription)
            #expect(await server.paths == ["login", "me", "me", "refresh"])
        } else {
            await model.abandonSession()
            #expect(await server.paths == ["login", "me", "logout"])
        }
        #expect(model.route == .signIn)
        #expect(model.password.isEmpty)
        #expect(await store.read() == nil)
    }
}

private actor ProfileRetryServer {
    private var replies: [StubReply]
    private(set) var paths: [String] = []

    init(replies: [StubReply]) {
        self.replies = replies
    }

    nonisolated func client(store: TestSessionStore = TestSessionStore()) throws -> BuddyClient {
        let config = try #require(APIConfiguration(baseURL: "https://localhost/api/v1"))
        let transport = APITransport(configuration: config) { request in
            try await self.respond(to: request)
        }
        return BuddyClient(transport: transport, store: store)
    }

    private func respond(to request: URLRequest) throws -> (Data, URLResponse) {
        let url = try #require(request.url)
        paths.append(url.lastPathComponent)
        let reply: StubReply
        switch url.path {
        case "/api/v1/auth/register", "/api/v1/auth/logout": reply = StubReply(204)
        case "/api/v1/auth/email/verify", "/api/v1/auth/login": reply = .login
        case "/api/v1/me":
            #expect(request.bearer == "Bearer first")
            #expect(request.httpMethod == "GET")
            reply = replies.isEmpty ? StubReply(500) : replies.removeFirst()
        case "/api/v1/auth/refresh": reply = StubReply(401)
        default: reply = StubReply(404)
        }
        let response = HTTPURLResponse(url: url, statusCode: reply.status, httpVersion: nil, headerFields: nil)
        return (Data(reply.body.utf8), try #require(response))
    }
}
