import APIClient
import Domain
import Foundation

extension BuddyClient {
    private struct Registration: Encodable {
        let email: String
        let password: String
        let consent: Bool
        let consentVersion = "v1"
    }

    private struct ResetTicket: Decodable {
        let resetToken: String
    }

    public func register(email: String, password: String, consent: Bool) async throws {
        let input = Registration(email: email, password: password, consent: consent)
        _ = try await transport.execute(APIRequest("auth/register", body: input)).checked()
    }

    public func verifyEmail(email: String, code: String) async throws -> BuddyProfile {
        try await signIn(APIRequest("auth/email/verify", body: ["email": email, "code": code]))
    }

    public func resendEmail(email: String) async throws {
        _ = try await transport.execute(APIRequest("auth/email/resend", body: ["email": email])).checked()
    }

    public func login(email: String, password: String) async throws -> BuddyProfile {
        try await signIn(APIRequest("auth/login", body: ["email": email, "password": password]))
    }

    public func forgotPassword(email: String) async throws {
        _ = try await transport.execute(APIRequest("auth/password/forgot", body: ["email": email])).checked()
    }

    public func verifyResetCode(email: String, code: String) async throws -> String {
        let request = try APIRequest("auth/password/verify-code", body: ["email": email, "code": code])
        let ticket = try await transport.execute(request).decoded(ResetTicket.self)
        guard !ticket.resetToken.isEmpty else { throw BuddyError.badResponse }
        return ticket.resetToken
    }

    public func resetPassword(token: String, newPassword: String) async throws {
        let body = ["resetToken": token, "newPassword": newPassword]
        _ = try await transport.execute(APIRequest("auth/password/reset", body: body)).checked()
        try await clear()
    }

    public func changePassword(password: String, newPassword: String) async throws {
        let body = ["password": password, "newPassword": newPassword]
        _ = try await authorized(APIRequest("auth/password/change", body: body)).checked()
        try await clear()
    }
}
