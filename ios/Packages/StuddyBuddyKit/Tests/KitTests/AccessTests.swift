import Domain
import Foundation
@testable import Networking
import Testing

@Test func signupRecoveryAndPasswordChangeUseSeparateCredentials() async throws {
    let store = TestSessionStore()
    let email = "a@example.org"
    let server = StubServer { request in
        let body = try request.json()
        #expect(request.httpMethod == "POST")
        if request.url?.path == "/api/v1/auth/password/change" {
            #expect(request.bearer == "Bearer first")
            #expect(body["password"] as? String == "temporary")
            return StubReply(204)
        }
        #expect(request.bearer == nil)
        switch request.url?.path {
        case "/api/v1/auth/register":
            #expect(body["consent"] as? Bool == true)
            #expect(body["consentVersion"] as? String == "v1")
        case "/api/v1/auth/email/resend", "/api/v1/auth/password/forgot":
            #expect(body["email"] as? String == email)
        case "/api/v1/auth/email/verify":
            #expect(body["code"] as? String == "003100")
            return .login
        case "/api/v1/auth/password/verify-code":
            #expect(body["code"] as? String == "001122")
            return StubReply(200, #"{"resetToken":"ticket"}"#)
        case "/api/v1/auth/password/reset":
            #expect(body["resetToken"] as? String == "ticket")
            #expect(body["newPassword"] as? String == "temporary")
            #expect(body["code"] == nil)
        default:
            return StubReply(404)
        }
        return StubReply(204)
    }
    let client = try server.client(store: store)
    try await client.register(email: email, password: "example1", consent: true)
    try await client.resendEmail(email: email)
    #expect(await store.read() == nil)
    let profile = try await client.verifyEmail(email: email, code: "003100")
    #expect(profile.email == email)
    #expect(await store.read() != nil)
    try await client.forgotPassword(email: email)
    let ticket = try await client.verifyResetCode(email: email, code: "001122")
    try await client.resetPassword(token: ticket, newPassword: "temporary")
    #expect(await store.read() == nil)
    _ = try await client.login(email: email, password: "temporary")
    try await client.changePassword(password: "temporary", newPassword: "example2")
    #expect(await store.read() == nil)
}

@Test func invalidFormReturnsFieldErrorsAndNeverSavesAToken() async throws {
    let store = TestSessionStore()
    let server = StubServer { _ in
        StubReply(400, #"{"code":"invalid_request","errors":{"email":["Проверьте адрес почты."]}}"#)
    }
    let client = try server.client(store: store)
    let problem = BuddyError.validation(["email": ["Проверьте адрес почты."]])
    await #expect(throws: problem) {
        try await client.verifyEmail(email: "invalid", code: "000000")
    }
    #expect(await store.read() == nil)
}
