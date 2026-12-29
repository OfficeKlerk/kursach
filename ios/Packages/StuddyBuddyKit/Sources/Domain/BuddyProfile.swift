import Foundation

public struct BuddyProfile: Identifiable, Hashable, Sendable {
    public var id: UUID
    public var email: String
    public var emailVerified = false
    public var displayName: String
    public var age: Int?
    public var birthDate = ""
    public var gender = ""
    public var traits: [String] = []
    public var about = ""
    public var photoID: UUID?
    public var certificateID: UUID?
    public var institution = ""
    public var direction = ""
    public var course: Int?
    public var educationLevel = ""
    public var jobTitle = ""
    public var employer = ""
    public var skills: [String] = []
    public var interests: [String] = []
    public var achievements: [String] = []
    public var achievementDetails: [String: String] = [:]
    public var telegram = ""
    public var availability = ""
    public var format = "both"
    public var campus = ""
    public var request: StudyRequest?
    public var matchID: UUID?
    public var chatID: UUID?

    public init(id: UUID = UUID(), email: String = "", displayName: String = "") {
        self.id = id
        self.email = email
        self.displayName = displayName
    }

    public var isComplete: Bool {
        [displayName, institution].allSatisfy { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    /// Only confirmed matches may offer a link, and the server supplies a username, never a URL.
    public var matchedTelegramURL: URL? {
        guard matchID != nil else { return nil }
        let username = telegram.hasPrefix("@") ? String(telegram.dropFirst()) : telegram
        guard username.wholeMatch(of: /[a-zA-Z0-9_]{3,32}/) != nil else { return nil }
        return URL(string: "https://t.me/\(username)")
    }
}

public struct StudyRequest: Codable, Hashable, Sendable {
    public var modeCode: String
    public var subject: String
    public var taskDescription: String
    public var offeredSubject: String
    public var topic = ""
    public var wishes = ""
    public var offeredDescription = ""

    public init(modeCode: String = "together", subject: String = "", taskDescription: String = "",
                offeredSubject: String = "") {
        self.modeCode = modeCode
        self.subject = subject
        self.taskDescription = taskDescription
        self.offeredSubject = offeredSubject
    }
}

public enum CatalogKind: String, Sendable, CaseIterable {
    case skills, interests, directions, subjects
}

public enum BuddyChoice: String, Sendable {
    case interested, skipped, hidden, deferred
}

public struct SearchFilters: Hashable, Sendable {
    public var subject: String
    public var format: String
    public var campus: String
    public var skill: String
    public var gender = ""
    public var educationLevel = ""
    public var offeredSubject = ""

    public init(subject: String = "", format: String = "", campus: String = "", skill: String = "") {
        self.subject = subject
        self.format = format
        self.campus = campus
        self.skill = skill
    }
}

public struct CandidatePage: Sendable, Equatable {
    public var items: [BuddyProfile]
    public var nextCursor: String?

    public init(items: [BuddyProfile] = [], nextCursor: String? = nil) {
        self.items = items
        self.nextCursor = nextCursor
    }
}

public struct ChoiceResult: Sendable, Equatable {
    public var matched: Bool
    public var matchID: UUID?
    public var chatID: UUID?
    public var telegram: String

    public init(matched: Bool = false, matchID: UUID? = nil, chatID: UUID? = nil, telegram: String = "") {
        self.matched = matched
        self.matchID = matchID
        self.chatID = chatID
        self.telegram = telegram
    }
}
