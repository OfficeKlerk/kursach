import Domain
import Foundation

private struct Education: Codable {
    let institution: String
    let direction: String?
    let course: Int?
    let level: String?
    let jobTitle: String?
    let employer: String?

    init(_ input: BuddyProfile) {
        institution = input.institution
        direction = input.direction.nonBlank
        course = input.course
        level = input.educationLevel.nonBlank
        jobTitle = input.jobTitle.nonBlank
        employer = input.employer.nonBlank
    }
}

private struct Achievement: Codable {
    let title: String
    let description: String?
}

struct Contacts: Codable {
    let telegram: String
}

struct RequestRecord: Codable {
    let modeCode: String
    let subject: String
    let taskDescription: String
    let offeredSubject: String?
    let topic: String?
    let wishes: String?
    let offeredDescription: String?

    init(_ input: StudyRequest) {
        modeCode = input.modeCode
        subject = input.subject
        taskDescription = input.taskDescription
        let isExchange = input.modeCode == "exchange"
        offeredSubject = isExchange ? input.offeredSubject : nil
        topic = isExchange ? nil : input.topic.nonBlank
        wishes = input.wishes.nonBlank
        offeredDescription = isExchange ? input.offeredDescription.nonBlank : nil
    }

    var request: StudyRequest {
        var result = StudyRequest(modeCode: modeCode, subject: subject, taskDescription: taskDescription,
                                  offeredSubject: offeredSubject ?? "")
        result.topic = topic ?? ""
        result.wishes = wishes ?? ""
        result.offeredDescription = offeredDescription ?? ""
        return result
    }
}

// Read and write models are deliberately separate: the app never submits an account ID or
// verification flags when editing a profile. Omitted private fields stay empty on public cards.
struct ProfileRecord: Decodable {
    let id: UUID
    let email: String?
    let emailVerified: Bool?
    let displayName: String?
    let age: Int?
    let birthDate: String?
    let gender: String?
    let traits: [String]?
    let certificateId: UUID?
    let about: String?
    let photoId: UUID?
    private let education: Education?
    let skills: [String]?
    let interests: [String]?
    private let achievements: [Achievement]?
    let contacts: Contacts?
    let availability: String?
    let format: String?
    let campus: String?
    let request: RequestRecord?
    let matchId: UUID?
    let chatId: UUID?

    var profile: BuddyProfile {
        var result = BuddyProfile(id: id, email: email ?? "", displayName: displayName ?? "")
        result.emailVerified = emailVerified ?? false
        result.age = age
        result.birthDate = birthDate ?? ""
        result.gender = gender ?? ""
        result.traits = traits ?? []
        result.certificateID = certificateId
        result.about = about ?? ""
        result.photoID = photoId
        result.institution = education?.institution ?? ""
        result.direction = education?.direction ?? ""
        result.course = education?.course
        result.educationLevel = education?.level ?? ""
        result.jobTitle = education?.jobTitle ?? ""
        result.employer = education?.employer ?? ""
        result.skills = skills ?? []
        result.interests = interests ?? []
        result.achievements = achievements?.map(\.title) ?? []
        for achievement in achievements ?? [] {
            result.achievementDetails[achievement.title] = achievement.description
        }
        result.telegram = contacts?.telegram ?? ""
        result.availability = availability ?? ""
        result.format = format ?? "both"
        result.campus = campus ?? ""
        result.request = request?.request
        result.matchID = matchId
        result.chatID = chatId
        return result
    }

    var publicProfile: BuddyProfile {
        var result = profile
        result.email = ""
        result.emailVerified = false
        result.birthDate = ""
        result.certificateID = nil
        if result.matchID == nil { result.telegram = "" }
        return result
    }
}

struct Onboarding: Encodable {
    let displayName: String
    let age: Int?
    let birthDate: String?
    let gender: String?
    let traits: [String]
    let certificateId: UUID?
    let about: String?
    let availability: String?
    let format: String?
    let campus: String?
    let photoId: UUID?
    private let education: Education
    let skills: [String]
    let interests: [String]
    private let achievements: [Achievement]
    let contacts: Contacts?

    init(_ input: BuddyProfile) {
        displayName = input.displayName
        birthDate = input.birthDate.nonBlank
        age = birthDate == nil ? input.age : nil
        gender = input.gender.nonBlank
        traits = input.traits
        certificateId = input.certificateID
        about = input.about.nonBlank
        availability = input.availability.nonBlank
        format = input.format.nonBlank
        campus = input.campus.nonBlank
        photoId = input.photoID
        education = Education(input)
        skills = input.skills
        interests = input.interests
        achievements = input.achievements.map { Achievement(title: $0, description: input.achievementDetails[$0]) }
        contacts = input.telegram.nonBlank.map(Contacts.init)
    }
}

extension String {
    var nonBlank: String? {
        let cleaned = trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? nil : cleaned
    }
}
