import APIClient
import Domain
import Foundation

private struct Page<Element: Decodable>: Decodable {
    let items: [Element]
    let nextCursor: String?
}

private struct CatalogItem: Decodable {
    let name: String
}

private struct PhotoReceipt: Decodable {
    let id: UUID
}

private struct ChoiceReceipt: Decodable {
    let matched: Bool
    let matchId: UUID?
    let chatId: UUID?
    let contacts: Contacts?
}

extension BuddyClient {
    public func me() async throws -> BuddyProfile {
        try await authorized(APIRequest("me")).decoded(ProfileRecord.self).profile
    }

    public func saveProfile(_ profile: BuddyProfile) async throws -> BuddyProfile {
        let request = try APIRequest("me/onboarding", method: "PUT", body: Onboarding(profile))
        return try await authorized(request).decoded(ProfileRecord.self).profile
    }

    public func uploadPhoto(_ data: Data, contentType: String) async throws -> UUID {
        let request = APIRequest(photo: data, contentType: contentType, key: UUID())
        return try await authorized(request).decoded(PhotoReceipt.self).id
    }

    public func photo(id: UUID) async throws -> Data {
        try await authorized(APIRequest("files/\(id.uuidString)")).checked()
    }

    public func catalog(_ category: CatalogKind) async throws -> [String] {
        var query = [URLQueryItem(name: "limit", value: "100")]
        var result: [String] = []
        var seen = Set<String>()
        while true {
            let request = APIRequest("catalog/\(category.rawValue)", query: query)
            let page = try await authorized(request).decoded(Page<CatalogItem>.self)
            result += page.items.map(\.name)
            guard let cursor = page.nextCursor else { return result }
            guard seen.insert(cursor).inserted else { throw BuddyError.badResponse }
            query = [query[0], URLQueryItem(name: "cursor", value: cursor)]
        }
    }

    public func currentRequest() async throws -> StudyRequest? {
        let response = try await authorized(APIRequest("me/request"))
        if response.status == 404 { return nil }
        return try response.decoded(RequestRecord.self).request
    }

    public func saveRequest(_ request: StudyRequest) async throws -> StudyRequest {
        let endpoint = try APIRequest("me/request", method: "PUT", body: RequestRecord(request))
        return try await authorized(endpoint).decoded(RequestRecord.self).request
    }

    public func candidates(filters: SearchFilters, cursor: String?) async throws -> CandidatePage {
        var query = [URLQueryItem(name: "limit", value: "20")]
        let fields = [("subject", filters.subject), ("format", filters.format),
                      ("campus", filters.campus), ("skill", filters.skill), ("gender", filters.gender),
                      ("educationLevel", filters.educationLevel), ("offeredSubject", filters.offeredSubject)]
        for (name, field) in fields {
            if let value = field.nonBlank { query.append(URLQueryItem(name: name, value: value)) }
        }
        if let cursor { query.append(URLQueryItem(name: "cursor", value: cursor)) }
        let response = try await authorized(APIRequest("candidates", query: query))
        let page = try response.decoded(Page<ProfileRecord>.self)
        return CandidatePage(items: page.items.map(\.publicProfile), nextCursor: page.nextCursor)
    }

    public func user(id: UUID) async throws -> BuddyProfile {
        try await authorized(APIRequest("users/\(id.uuidString)")).decoded(ProfileRecord.self).publicProfile
    }

    public func choose(id: UUID, kind: BuddyChoice) async throws -> ChoiceResult {
        let endpoint = try APIRequest("users/\(id.uuidString)/choice", method: "PUT", body: ["kind": kind.rawValue])
        let result = try await authorized(endpoint).decoded(ChoiceReceipt.self)
        guard result.matched, let pair = result.matchId else { return ChoiceResult(matched: result.matched) }
        return ChoiceResult(matched: true, matchID: pair, chatID: result.chatId,
                            telegram: result.contacts?.telegram ?? "")
    }

    public func matches() async throws -> [BuddyProfile] {
        try await authorized(APIRequest("matches")).decoded(Page<ProfileRecord>.self).items.map(\.publicProfile)
    }
}
