import Foundation

public extension Notification.Name {
    static let buddySessionExpired = Notification.Name("StuddyBuddy.sessionExpired")
}

public protocol BuddyService: Sendable {
    func restore() async throws -> BuddyProfile?
    func register(email: String, password: String, consent: Bool) async throws
    func verifyEmail(email: String, code: String) async throws -> BuddyProfile
    func resendEmail(email: String) async throws
    func login(email: String, password: String) async throws -> BuddyProfile
    func forgotPassword(email: String) async throws
    func verifyResetCode(email: String, code: String) async throws -> String
    func resetPassword(token: String, newPassword: String) async throws
    func changePassword(password: String, newPassword: String) async throws
    func logout() async throws

    func me() async throws -> BuddyProfile
    func saveProfile(_ profile: BuddyProfile) async throws -> BuddyProfile
    func uploadPhoto(_ data: Data, contentType: String) async throws -> UUID
    func photo(id: UUID) async throws -> Data
    func catalog(_ category: CatalogKind) async throws -> [String]
    func currentRequest() async throws -> StudyRequest?
    func saveRequest(_ request: StudyRequest) async throws -> StudyRequest
    func candidates(filters: SearchFilters, cursor: String?) async throws -> CandidatePage
    func user(id: UUID) async throws -> BuddyProfile
    func choose(id: UUID, kind: BuddyChoice) async throws -> ChoiceResult
    func matches() async throws -> [BuddyProfile]
}

public enum BuddyError: Error, Equatable, LocalizedError {
    case unauthorized
    case validation([String: [String]])
    case server(String)
    case offline
    case profileUnavailable
    case badResponse
    case storage

    public var errorDescription: String? {
        switch self {
        case .unauthorized:
            "Сессия истекла. Войдите снова."
        case .validation(let fields):
            fields.keys.sorted().compactMap { fields[$0]?.first }.first ?? "Проверьте заполненные поля."
        case .server(let message):
            message
        case .offline:
            "Не удалось связаться с сервером. Проверьте подключение и повторите попытку."
        case .profileUnavailable:
            "Вход выполнен, но загрузить анкету не удалось. Попробуй ещё раз."
        case .badResponse:
            "Не удалось прочитать ответ сервера. Попробуйте ещё раз."
        case .storage:
            "Не удалось получить доступ к защищённому хранилищу. Разблокируйте устройство и повторите попытку."
        }
    }
}
