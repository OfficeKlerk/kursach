import APIClient
import CoreGraphics
import Domain
import Foundation
import Networking
import Security

// Trust only the local, one-run CA. The system keychain and the app remain untouched.
private final class TestTLS: NSObject, URLSessionDelegate {
    let root: Data
    let port: Int

    init(root: Data, port: Int) {
        self.root = root
        self.port = port
    }

    func urlSession(
        _ session: URLSession, didReceive challenge: URLAuthenticationChallenge,
        completionHandler: @escaping @Sendable (URLSession.AuthChallengeDisposition, URLCredential?) -> Void
    ) {
        let space = challenge.protectionSpace
        guard space.host == "127.0.0.1", space.port == port,
              space.authenticationMethod == NSURLAuthenticationMethodServerTrust,
              let trust = space.serverTrust, let cert = SecCertificateCreateWithData(nil, root as CFData),
              SecTrustSetAnchorCertificates(trust, [cert] as CFArray) == errSecSuccess,
              SecTrustSetAnchorCertificatesOnly(trust, true) == errSecSuccess,
              SecTrustEvaluateWithError(trust, nil) else {
            completionHandler(.cancelAuthenticationChallenge, nil)
            return
        }
        completionHandler(.useCredential, URLCredential(trust: trust))
    }
}

private actor Store: SessionStore {
    private var data: Data?
    func read() -> Data? { data }
    func set(_ value: Data?) { data = value }
}

private struct Failure: Error, CustomStringConvertible {
    let description: String
    init(_ reason: String) { description = reason }
}

private func check(_ condition: Bool, _ why: String) throws {
    if !condition { throw Failure(why) }
}

private func inbox(_ name: String) throws -> String {
    // The local SMTP receiver writes the recipient and code to an anonymous pipe.
    guard let message = readLine(), message.hasPrefix(name + " ") else {
        throw Failure("Expected email for " + name)
    }
    let code = String(message.dropFirst(name.count + 1))
    try check(code.count == 6 && code.allSatisfy(\.isNumber), "SMTP did not deliver a six-digit code")
    return code
}

private func certificatePDF() throws -> Data {
    let output = NSMutableData()
    var bounds = CGRect(x: 0, y: 0, width: 100, height: 100)
    guard let consumer = CGDataConsumer(data: output),
          let context = CGContext(consumer: consumer, mediaBox: &bounds, nil) else {
        throw Failure("Could not create a test PDF")
    }
    context.beginPDFPage(nil)
    context.stroke(bounds.insetBy(dx: 10, dy: 10))
    context.endPDFPage()
    context.closePDF()
    return output as Data
}

private func privateCard(_ profile: BuddyProfile) throws {
    try check(profile.email.isEmpty && profile.certificateID == nil &&
              profile.birthDate.isEmpty && !profile.emailVerified,
              "Public card leaked private data")
}

private func profile(_ empty: BuddyProfile, name: String, handle: String) -> BuddyProfile {
    var profile = empty
    profile.displayName = name
    profile.telegram = handle
    profile.traits = ["Добрый", "Любознательный", "Открытый"]
    profile.gender = "female"
    profile.birthDate = "2001-02-19"
    profile.campus = "Москва"
    profile.about = "Учусь на программиста"
    profile.availability = "После занятий"
    profile.institution = "ВШЭ"
    profile.course = 2
    profile.educationLevel = "bachelor"
    profile.direction = "Программная инженерия"
    profile.jobTitle = "Стажёр"
    profile.employer = "Студия"
    profile.achievements = ["Олимпиада"]
    profile.achievementDetails = ["Олимпиада": "Финал"]
    profile.skills = ["C++", "SQL"]
    profile.interests = ["Спорт", "Дизайн"]
    return profile
}

@main
private enum Scenario {
    static func main() async {
        do {
            try await exercise()
        } catch {
            print("FAILED", error)
            exit(1)
        }
    }

    private static func exercise() async throws {
        guard CommandLine.arguments.count == 3,
              let config = APIConfiguration(baseURL: CommandLine.arguments[1] + "/api/v1"),
              config.baseURL.host == "127.0.0.1",
              let port = config.baseURL.port else { throw Failure("Use python3 tools/BuddySmoke/run.py") }
        let root = try Data(contentsOf: URL(filePath: CommandLine.arguments[2]))
        let delegate = TestTLS(root: root, port: port)
        let session = URLSession(configuration: .ephemeral, delegate: delegate, delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        try await ReadinessProbe(configuration: config, session: session).check()
        print("PASS HTTPS /health/ready")
        let savedSession = Store()
        let first = BuddyClient(configuration: config, store: savedSession, session: session)
        let second = BuddyClient(configuration: config, store: Store(), session: session)
        let oldSession = BuddyClient(configuration: config, store: Store(), session: session)
        let reopened = BuddyClient(configuration: config, store: savedSession, session: session)
        let (signed, bobAccount) = try await registerAndRecover(first, second, oldSession)
        let (alice, bob) = try await onboarding(first, second, signed, bobAccount, reopened)
        try await together(first, second, alice, bob)
        try await exchangeAndMatch(first, second, alice, bob)
        try await first.logout()
        try await second.logout()
        try check(try await reopened.restore() == nil, "Old session remained valid after logout")
        print("PASS logout revocation")
    }

    private static func registerAndRecover(
        _ first: BuddyClient, _ second: BuddyClient, _ oldSession: BuddyClient
    ) async throws -> (BuddyProfile, BuddyProfile) {
        let aliceEmail = "alice@studdy.invalid", bobEmail = "bob@studdy.invalid"
        let alicePassword = UUID().uuidString
        let bobPassword = UUID().uuidString
        let changed = UUID().uuidString
        try await first.register(email: aliceEmail, password: alicePassword, consent: true)
        let aliceAccount = try await first.verifyEmail(email: aliceEmail, code: inbox("alice-verification"))
        try await second.register(email: bobEmail, password: bobPassword, consent: true)
        let bobAccount = try await second.verifyEmail(email: bobEmail, code: inbox("bob-verification"))
        try check(aliceAccount.id != bobAccount.id && aliceAccount.email == aliceEmail &&
                  bobAccount.email == bobEmail && aliceAccount.emailVerified && bobAccount.emailVerified,
                  "Registration or email confirmation did not produce two verified users")
        try check(!aliceAccount.isComplete && !bobAccount.isComplete, "A fresh user should start in onboarding")
        print("PASS two sign-ups, SMTP codes, confirmation, /me")
        _ = try await oldSession.login(email: aliceEmail, password: alicePassword)
        try await first.forgotPassword(email: aliceEmail)
        let ticket = try await first.verifyResetCode(email: aliceEmail, code: inbox("alice-recovery"))
        try await first.resetPassword(token: ticket, newPassword: changed)
        try check(try await oldSession.restore() == nil, "Existing session survived password reset")
        do {
            _ = try await first.login(email: aliceEmail, password: alicePassword)
            throw Failure("Old password still works")
        } catch BuddyError.server {
            // The runner verifies the HTTP status in the server audit log.
        }
        let signed = try await first.login(email: aliceEmail, password: changed)
        try check(signed.id == aliceAccount.id && signed.emailVerified, "Wrong account after recovery")
        print("PASS SMTP recovery, revoked old session, refused previous password, new login")
        return (signed, bobAccount)
    }

    private static func onboarding(
        _ first: BuddyClient, _ second: BuddyClient, _ signed: BuddyProfile,
        _ bobAccount: BuddyProfile, _ reopened: BuddyClient
    ) async throws -> (BuddyProfile, BuddyProfile) {
        for category in CatalogKind.allCases {
            try check(!(try await first.catalog(category)).isEmpty, "Missing catalog")
        }
        guard let png = Data(base64Encoded:
            "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII="
        ) else { throw Failure("Invalid PNG fixture") }
        let pdf = try certificatePDF()
        var alice = profile(signed, name: "Алиса", handle: "alice_student")
        let bob = profile(bobAccount, name: "Борис", handle: "bob_student")
        let photo = try await first.uploadPhoto(png, contentType: "image/png")
        let certificate = try await first.uploadPhoto(pdf, contentType: "application/pdf")
        alice.photoID = photo
        alice.certificateID = certificate
        let savedAlice = try await first.saveProfile(alice)
        let savedBob = try await second.saveProfile(bob)
        try check(savedAlice.age != nil && savedAlice.isComplete && savedBob.isComplete,
                  "Incomplete onboarding")
        alice.age = savedAlice.age
        try check(savedAlice == alice, "Round-trip lost a profile field")
        try check(try await first.me() == savedAlice, "Alice GET after save failed")
        try check(try await second.me() == savedBob, "Bob GET after save failed")
        try check(try await first.photo(id: photo) == png, "Owner photo did not round-trip")
        try check(try await first.photo(id: certificate) == pdf, "Owner PDF did not round-trip")
        try check(try await reopened.restore() == savedAlice, "Restored session should fetch the saved profile")
        try check(try await first.currentRequest() == nil, "Expected no initial request")
        print("PASS catalogs, profile persistence, restored session, photo and private certificate")
        return (savedAlice, savedBob)
    }

    private static func together(
        _ first: BuddyClient, _ second: BuddyClient, _ alice: BuddyProfile, _ bob: BuddyProfile
    ) async throws {
        guard let photo = alice.photoID else { throw Failure("Missing published photo ID") }
        var together = StudyRequest(subject: "C++", taskDescription: "Подготовиться к экзамену")
        together.topic = "Память"
        together.wishes = "Утром"
        try check(try await first.saveRequest(together) == together, "Together creation failed")
        try check(try await second.saveRequest(together) == together, "Bob's together request failed")
        together.topic = "Массивы"
        try check(try await first.saveRequest(together) == together, "Request editing failed")
        try check(try await first.currentRequest() == together, "Edited request not persisted")
        let filters = SearchFilters(subject: "C++", format: "online", campus: "Москва", skill: "C++")
        let initial = try await first.candidates(filters: filters, cursor: nil)
        try check(initial.items.map(\.id) == [bob.id] && initial.items[0].telegram.isEmpty,
                  "Together candidates or privacy failed")
        try privateCard(initial.items[0])
        let fetched = try await second.photo(id: photo)
        try check(try await first.photo(id: photo) == fetched, "Published profile photo did not round-trip")
        print("PASS edited together request, C++ and Cyrillic filters, hidden contact, published avatar")
    }

    private static func exchangeAndMatch(
        _ first: BuddyClient, _ second: BuddyClient, _ alice: BuddyProfile, _ bob: BuddyProfile
    ) async throws {
        guard let certificate = alice.certificateID else { throw Failure("Missing certificate ID") }
        var aliceRequest = StudyRequest(
            modeCode: "exchange", subject: "C++", taskDescription: "Нужны алгоритмы", offeredSubject: "SQL"
        )
        aliceRequest.wishes = "В выходные"
        aliceRequest.offeredDescription = "Помогу с JOIN"
        let bobRequest = StudyRequest(
            modeCode: "exchange", subject: "SQL", taskDescription: "Как писать запросы", offeredSubject: "C++"
        )
        try check(try await first.saveRequest(aliceRequest) == aliceRequest, "Mode switch to exchange failed")
        let incompatible = try await first.candidates(filters: SearchFilters(), cursor: nil)
        try check(incompatible.items.isEmpty, "Incompatible requests appeared")
        try check(try await second.saveRequest(bobRequest) == bobRequest, "Reciprocal request persistence failed")
        try check(try await first.me().request == aliceRequest, "GET /me lost the exchange request")
        var exchange = SearchFilters(format: "offline", campus: "Москва", skill: "C++")
        exchange.gender = "female"
        exchange.educationLevel = "bachelor"
        exchange.offeredSubject = "C++"
        let found = try await first.candidates(filters: exchange, cursor: nil)
        try check(found.items.map(\.id) == [bob.id] && found.items.first?.request == bobRequest,
                  "Reciprocal filtering failed")
        let before = try await second.user(id: alice.id)
        try privateCard(before)
        try check(before.telegram.isEmpty && before.chatID == nil, "Contact visible before first interest")
        let interest = try await first.choose(id: bob.id, kind: .interested)
        try check(!interest.matched && interest.telegram.isEmpty, "One-sided interest exposed Telegram")
        try check(try await second.user(id: alice.id).telegram.isEmpty, "Telegram visible before reciprocity")
        try check(try await first.matches().isEmpty, "One-sided interest already shows a match")
        print("PASS complementary exchange, education/gender filters, privacy on one-sided interest")
        let reciprocal = try await second.choose(id: alice.id, kind: .interested)
        let again = try await first.choose(id: bob.id, kind: .interested)
        try check(reciprocal.matched && reciprocal.matchID != nil && reciprocal.chatID != nil &&
                  reciprocal.telegram == alice.telegram && again.telegram == bob.telegram &&
                  again.matchID == reciprocal.matchID && again.chatID == reciprocal.chatID,
                  "Incorrect reciprocal match")
        let aMatches = try await first.matches(), bMatches = try await second.matches()
        try check(aMatches.count == 1 && bMatches.count == 1 && aMatches.first?.id == bob.id &&
                  bMatches.first?.id == alice.id && aMatches.first?.telegram == bob.telegram &&
                  bMatches.first?.telegram == alice.telegram, "Match list is inconsistent")
        let after = try await second.user(id: alice.id)
        try privateCard(after)
        try check(after.telegram == alice.telegram, "No contact on matched card")
        do {
            _ = try await second.photo(id: certificate)
            throw Failure("Partner can retrieve the certificate")
        } catch BuddyError.server {
            // The runner checks for a 404, even with a valid match.
        }
        print("PASS reciprocal interest, one shared match/chat, Telegram only after match, PDF stays private")
    }
}
