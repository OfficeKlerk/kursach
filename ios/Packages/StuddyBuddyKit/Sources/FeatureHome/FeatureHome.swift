import Domain
import Foundation
import Observation

public enum HomeRoute: FeatureRoute {
    case overview
    case notifications
}

@MainActor
@Observable
final class MatchList {
    private(set) var profiles: [BuddyProfile]?
    private(set) var error: String?
    private var activeLoad: UUID?
    var loading: Bool { activeLoad != nil }

    func load(using service: any BuddyService) async {
        // A tab can reappear while its cancelled request is still unwinding.
        let token = UUID()
        activeLoad = token
        error = nil
        defer { if activeLoad == token { activeLoad = nil } }
        do {
            let entries = try await service.matches()
            guard activeLoad == token, !Task.isCancelled else { return }
            profiles = entries.filter { $0.matchID != nil }
        } catch is CancellationError {
            return
        } catch {
            guard activeLoad == token, !Task.isCancelled else { return }
            profiles = nil
            self.error = (error as? BuddyError)?.localizedDescription ?? "Не удалось загрузить мэтчи."
        }
    }
}

extension BuddyProfile {
    var nameWithAge: String {
        if let age { return "\(displayName), \(age)" }
        return displayName
    }

    var studyFormat: String? {
        switch format {
        case "online": "Онлайн"
        case "offline": "Очно"
        case "both": "Онлайн и очно"
        default: nil
        }
    }
}
