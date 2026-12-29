import Domain
import Foundation
import Observation

public enum AuthRoute: FeatureRoute {
    case welcome
    case about
    case signIn
    case registration
    case confirmEmail
    case resumeProfile
    case passwordRecovery
    case resetCode
    case newPassword
}

@MainActor
@Observable
final class AccessModel {
    private let service: any BuddyService
    private var history: [AuthRoute] = []
    private var resetToken: String?
    private var registrationName: String?
    private(set) var busy = false
    private(set) var resendAfter = Date.distantPast
    private(set) var error: String?
    private(set) var notice: String?
    var name = ""
    var email = ""
    var password = ""
    var confirmation = ""
    var code = ""
    var consent = false

    init(service: any BuddyService) {
        self.service = service
    }

    var route: AuthRoute { history.last ?? .welcome }
    var address: String { email.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var displayName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var validEmail: Bool {
        address.utf16.count <= 254 &&
        address.wholeMatch(of: /[^\s@]+@[^\s@.]+(\.[^\s@.]+)+/) != nil
    }

    var validPassword: Bool {
        (8...128).contains(password.utf16.count) &&
        !password.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var canSubmit: Bool {
        guard !busy else { return false }
        switch route {
        case .resumeProfile:
            return true
        case .signIn:
            return validEmail && validPassword
        case .registration:
            return !displayName.isEmpty && validEmail && validPassword && password == confirmation && consent
        case .passwordRecovery:
            return validEmail
        case .confirmEmail, .resetCode:
            return code.wholeMatch(of: /[0-9]{6}/) != nil
        case .newPassword:
            return resetToken != nil && validPassword && password == confirmation
        case .welcome, .about:
            return false
        }
    }

    func show(_ destination: AuthRoute) {
        guard !busy else { return }
        if (route == .signIn && destination == .registration) || (route == .registration && destination == .signIn) {
            history.removeLast()
        }
        clearForm()
        history.append(destination)
    }

    func back() {
        guard !busy, !history.isEmpty, route != .resumeProfile else { return }
        clearForm()
        history.removeLast()
        if route == .welcome || route == .about {
            email = ""
            name = ""
        }
    }

    private func clearForm() {
        registrationName = nil
        password = ""
        confirmation = ""
        resetToken = nil
        code = ""
        consent = false
        clearMessages()
    }

    func clearMessages() {
        error = nil
        notice = nil
    }

    private func sentCode(for destination: AuthRoute) {
        clearForm()
        resendAfter = .now.addingTimeInterval(60)
        if route == destination {
            notice = "Проверь почту ещё раз. Введи код из последнего письма."
        } else {
            history.append(destination)
        }
    }

    func resend(now: Date = .now) async {
        guard !busy, now >= resendAfter, route == .confirmEmail || route == .resetCode else { return }
        busy = true
        clearMessages()
        defer { busy = false }
        do {
            if route == .confirmEmail {
                try await service.resendEmail(email: address)
            } else {
                try await service.forgotPassword(email: address)
            }
            sentCode(for: route)
        } catch {
            report(error)
        }
    }

    func submit() async -> BuddyProfile? {
        guard canSubmit else { return nil }
        busy = true
        clearMessages()
        defer { busy = false }
        do {
            switch route {
            case .signIn, .confirmEmail, .resumeProfile:
                return try await completeSignIn()
            case .registration:
                try await service.register(email: address, password: password, consent: consent)
                sentCode(for: .confirmEmail)
            case .passwordRecovery:
                try await service.forgotPassword(email: address)
                sentCode(for: .resetCode)
            case .resetCode:
                resetToken = try await service.verifyResetCode(email: address, code: code)
                code = ""
                // A used code cannot be confirmed again. Back returns to the email form.
                history.removeLast()
                history.append(.newPassword)
            case .newPassword:
                try await finishReset()
            case .welcome, .about:
                break
            }
        } catch {
            report(error)
        }
        return nil
    }

    private func completeSignIn() async throws -> BuddyProfile? {
        do {
            var profile: BuddyProfile
            switch route {
            case .signIn:
                profile = try await service.login(email: address, password: password)
            case .confirmEmail:
                registrationName = displayName
                profile = try await service.verifyEmail(email: address, code: code)
            case .resumeProfile:
                profile = try await service.me()
            default:
                return nil
            }
            if let registrationName, profile.displayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                profile.displayName = registrationName
            }
            clearForm()
            return profile
        } catch BuddyError.profileUnavailable {
            // The credentials are already stored and the email code is spent. Retry only GET /me.
            password = ""
            code = ""
            history = [.resumeProfile]
            throw BuddyError.profileUnavailable
        } catch BuddyError.unauthorized {
            clearForm()
            history = [.signIn]
            throw BuddyError.unauthorized
        }
    }

    func abandonSession() async {
        guard !busy, route == .resumeProfile else { return }
        busy = true
        defer { busy = false }
        clearForm()
        do {
            try await service.logout()
        } catch {
            report(error)
        }
        history = [.signIn]
    }

    private func finishReset() async throws {
        guard let resetToken else { return }
        try await service.resetPassword(token: resetToken, newPassword: password)
        clearForm()
        history = [.signIn]
        notice = "Пароль изменён. Войди с новым паролем."
    }

    private func report(_ failure: Error) {
        guard !(failure is CancellationError) else { return }
        error = (failure as? BuddyError)?.localizedDescription ?? "Не удалось выполнить запрос. Попробуй ещё раз."
    }
}
