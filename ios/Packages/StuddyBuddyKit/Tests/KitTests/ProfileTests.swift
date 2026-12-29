import Domain
import Foundation
@testable import Networking
import Testing

@Test func onboardingPreservesEducationAndCertificateWithoutWritingAccountFields() async throws {
    let certificate = UUID()
    let server = StubServer { request in
        #expect(request.url?.path == "/api/v1/me/onboarding")
        #expect(request.httpMethod == "PUT")
        let fields = try request.json()
        for key in ["id", "email", "emailVerified", "age", "request", "chatId", "matchId"] {
            #expect(fields[key] == nil)
        }
        let education = try #require(fields["education"] as? [String: String])
        #expect(education["level"] == "master")
        #expect(education["employer"] == "Example")
        #expect(fields["certificateId"] as? String == certificate.uuidString)
        var saved = fields
        saved["id"] = UUID().uuidString
        let data = try JSONSerialization.data(withJSONObject: saved)
        return StubReply(200, try #require(String(data: data, encoding: .utf8)))
    }
    let client = try server.client()
    var profile = try await client.login(email: "a@example.org", password: "example")
    #expect(!profile.isComplete)
    profile.displayName = "Анна"
    profile.age = 20
    profile.gender = "female"
    profile.birthDate = "2006-01-11"
    profile.institution = "ВШЭ"
    profile.educationLevel = "master"
    profile.employer = "Example"
    profile.certificateID = certificate
    profile.achievements = ["Олимпиада"]
    profile.achievementDetails = ["Олимпиада": "Математика"]
    profile.traits = ["Любознательная"]
    profile.telegram = "@student"
    let saved = try await client.saveProfile(profile)
    #expect(saved.isComplete)
    #expect(saved.birthDate == profile.birthDate)
    #expect(saved.certificateID == certificate)
    #expect(saved.achievementDetails == profile.achievementDetails)
    #expect(saved.traits == profile.traits)
    #expect(saved.telegram == profile.telegram)
}

@Test(arguments: ["exchange", "together"])
func switchingModeOmitsUnrelatedFields(mode: String) async throws {
    let server = StubServer { request in
        #expect(request.url?.path == "/api/v1/me/request")
        if request.httpMethod == "GET" { return StubReply(404) }
        #expect(request.httpMethod == "PUT")
        let fields = try request.json()
        #expect((fields["offeredSubject"] != nil) == (mode == "exchange"))
        #expect((fields["offeredDescription"] != nil) == (mode == "exchange"))
        #expect((fields["topic"] != nil) == (mode == "together"))
        let data = try #require(request.httpBody)
        return StubReply(200, try #require(String(data: data, encoding: .utf8)))
    }
    let client = try server.client()
    _ = try await client.login(email: "a@example.org", password: "example")
    #expect(try await client.currentRequest() == nil)
    var input = StudyRequest(modeCode: mode, subject: "C++", taskDescription: "Проект", offeredSubject: "Swift")
    input.wishes = "По утрам"
    input.offeredDescription = "Работа с массивами"
    input.topic = "Память"
    let result = try await client.saveRequest(input)
    #expect(result.modeCode == mode)
    #expect(result.wishes == input.wishes)
    #expect(result.offeredDescription == (mode == "exchange" ? input.offeredDescription : ""))
    #expect(result.topic == (mode == "together" ? input.topic : ""))
}

@Test func candidateQueryEscapesPlusAndDoesNotRevealContactBeforeMatch() async throws {
    let other = UUID()
    let pair = UUID()
    let server = StubServer { request in
        if request.url?.path == "/api/v1/candidates" {
            let query = try #require(request.url?.query)
            #expect(query.contains("subject=C%2B%2B"))
            #expect(query.contains("cursor=next%2Bpage"))
            #expect(query.contains("educationLevel=master"))
            #expect(!query.contains("campus="))
            return StubReply(200, """
            {"items":[{"id":"\(other)","displayName":"Анна","email":"a@example.org","birthDate":"2006-01-11",
            "contacts":{"telegram":"@ann_example"}}],"nextCursor":"last"}
            """)
        }
        #expect(request.url?.path == "/api/v1/users/\(other)/choice")
        #expect(request.httpMethod == "PUT")
        let body = try request.json()
        let matched = body["kind"] as? String == "interested"
        return StubReply(200, """
        {"matched":\(matched),"matchId":"\(pair)","contacts":{"telegram":"@ann_example"}}
        """)
    }
    let client = try server.client()
    _ = try await client.login(email: "a@example.org", password: "example")
    var filters = SearchFilters(subject: " C++ ", campus: " ")
    filters.educationLevel = "master"
    let page = try await client.candidates(filters: filters, cursor: "next+page")
    #expect(page.items.first?.telegram == "")
    #expect(page.items.first?.email == "")
    #expect(page.items.first?.birthDate == "")
    #expect(page.nextCursor == "last")
    let later = try await client.choose(id: other, kind: .deferred)
    #expect(later.telegram.isEmpty)
    let match = try await client.choose(id: other, kind: .interested)
    #expect(match.telegram == "@ann_example")
}
