import Domain
@testable import FeatureSearch
import Foundation
import Testing

@MainActor
struct SearchFlowTests {
    @Test func previewRequiresFieldsAndNeverPersistsAnIncompleteRequest() async throws {
        let server = StubServer { _ in StubReply(500) }
        let model = SearchModel(service: try server.client(), profile: BuddyProfile(), onSaved: { _ in },
                                onMatched: {})
        #expect(model.screen == .modes)
        model.select(exchange: true)
        model.request.subject = "  Химия   "
        model.request.taskDescription = "Атомы"
        model.request.offeredSubject = "  "
        model.preview()
        #expect(model.problem != nil)
        #expect(model.screen == .form)
        model.problem = nil
        model.request.offeredSubject = "Математика"
        model.request.topic = "Черновик из совместного режима"
        model.preview()
        #expect(model.screen == .preview)
        #expect(model.request.subject == "Химия")
        #expect(model.request.topic.isEmpty)
        #expect(await server.requests.isEmpty)
    }

    private func searchServer(user: UUID, other: UUID, pair: UUID) -> StubServer {
        StubServer { request in
            switch request.url?.lastPathComponent {
            case "request":
                let bytes = try #require(request.httpBody)
                return StubReply(200, try #require(String(data: bytes, encoding: .utf8)))
            case "candidates":
                if request.url?.query?.contains("cursor=second") == true {
                    return StubReply(200, #"{"items":[{"id":"\#(other)","displayName":"Анна"}]}"#)
                }
                return StubReply(200, #"{"items":[{"id":"\#(user)","displayName":"Леон"}],"nextCursor":"second"}"#)
            case "choice":
                if request.url?.path.contains(user.uuidString) == true {
                    return StubReply(200, #"{"matched":false}"#)
                }
                return StubReply(200, """
                {"matched":true,"matchId":"\(pair)","contacts":{"telegram":"ann_example"}}
                """)
            default:
                return StubReply(404)
            }
        }
    }

    @Test func saveThenFindOnlyRevealsContactForMutualChoice() async throws {
        let user = UUID()
        let other = UUID()
        let pair = UUID()
        let client = try searchServer(user: user, other: other, pair: pair).client()
        let profile = try await client.login(email: "a@example.org", password: "example1")
        var saved: StudyRequest?
        var matched = false
        let model = SearchModel(service: client, profile: profile, onSaved: { saved = $0 },
                                onMatched: { matched = true })
        model.select(exchange: false)
        model.request = StudyRequest(subject: "Химия", taskDescription: "Атомы")
        model.preview()
        model.action = .search
        await model.run()
        #expect(saved == model.request)
        #expect(model.screen == .results)
        #expect(model.candidate?.id == user)
        #expect(model.match == nil)
        model.action = .choose(.skipped)
        await model.run()
        #expect(model.candidate?.id == other)
        #expect(!matched)
        model.action = .choose(.interested)
        await model.run()
        #expect(matched)
        #expect(model.match?.matchID == pair)
        #expect(model.match?.telegram == "ann_example")
        #expect(model.screen == .match)
        model.continueSearch()
        #expect(model.screen == .results)
        #expect(model.candidate == nil)
        #expect(model.match == nil)
    }

    @Test func savedRequestOpensInPreviewAndFailedChoiceKeepsCard() async throws {
        let user = UUID()
        let server = StubServer { request in
            if request.url?.lastPathComponent == "candidates" {
                return StubReply(200, #"{"items":[{"id":"\#(user)","displayName":"Арина"}]}"#)
            }
            return StubReply(500)
        }
        let client = try server.client()
        var profile = try await client.login(email: "a@example.org", password: "example1")
        profile.request = StudyRequest(subject: "История", taskDescription: "XX век")
        let model = SearchModel(service: client, profile: profile, onSaved: { _ in Issue.record("Лишний PUT") },
                                onMatched: { Issue.record("Нет взаимного выбора") })
        #expect(model.screen == .preview)
        model.action = .search
        await model.run()
        #expect(model.screen == .results)
        model.action = .choose(.interested)
        await model.run()
        #expect(model.problem != nil)
        #expect(model.candidate?.id == user)
        #expect(model.action == nil)
    }
}
