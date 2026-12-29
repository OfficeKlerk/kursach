import Domain
@testable import FeatureHome
import Foundation
import Testing

@MainActor
struct HomeTests {
    @Test func refreshShowsOnlyMatchedProfilesAndDropsRevokedData() async throws {
        let partner = UUID()
        let matched = UUID()
        let server = StubServer { request in
            #expect(request.url?.path == "/api/v1/matches")
            #expect(request.bearer == "Bearer first")
            return StubReply(200, """
            {"items":[
                {"id":"\(partner)","displayName":"Анна","matchId":"\(matched)","age":20,
                 "contacts":{"telegram":"@ann_example"},
                 "request":{"modeCode":"together","subject":"Алгебра","taskDescription":"Матрицы"}},
                {"id":"\(UUID())","displayName":"Алексей","contacts":{"telegram":"someone"}}
            ]}
            """)
        }
        let client = try server.client()
        _ = try await client.login(email: "a@example.org", password: "example")
        let feed = MatchList()
        await feed.load(using: client)
        #expect(feed.error == nil)
        #expect(feed.profiles?.count == 1)
        let profile = try #require(feed.profiles?.first)
        #expect(profile.id == partner)
        #expect(profile.nameWithAge == "Анна, 20")
        #expect(profile.request?.subject == "Алгебра")
        #expect(profile.matchedTelegramURL?.absoluteString == "https://t.me/ann_example")

        let denied = StubServer { _ in StubReply(403) }
        let otherClient = try denied.client()
        _ = try await otherClient.login(email: "a@example.org", password: "example")
        await feed.load(using: otherClient)
        #expect(feed.profiles == nil)
        #expect(feed.error != nil)
        #expect(!feed.loading)
    }

    @Test func emptyMatchesAreNotReportedAsAnError() async throws {
        let server = StubServer { _ in StubReply(200, #"{"items":[]}"#) }
        let client = try server.client()
        _ = try await client.login(email: "a@example.org", password: "example")
        let feed = MatchList()
        await feed.load(using: client)
        #expect(feed.error == nil)
        #expect(feed.profiles == [])
    }

    @Test func staleLoadCannotOverwriteANewerRefresh() async throws {
        let began = AsyncStream<Void>.makeStream()
        let resume = AsyncStream<Void>.makeStream()
        let slowServer = StubServer { _ in
            began.continuation.yield()
            var gate = resume.stream.makeAsyncIterator()
            _ = await gate.next()
            return StubReply(500)
        }
        let currentServer = StubServer { _ in StubReply(200, #"{"items":[]}"#) }
        let slow = try slowServer.client()
        let current = try currentServer.client()
        _ = try await slow.login(email: "a@example.org", password: "example")
        _ = try await current.login(email: "a@example.org", password: "example")
        let feed = MatchList()
        let first = Task { await feed.load(using: slow) }
        var started = began.stream.makeAsyncIterator()
        _ = await started.next()
        await feed.load(using: current)
        resume.continuation.finish()
        await first.value
        #expect(feed.error == nil)
        #expect(feed.profiles == [])
        #expect(!feed.loading)
    }

    @Test func telegramRequiresMatchAndRejectsLinksAndPathComponents() {
        var user = BuddyProfile()
        user.telegram = "buddy_123"
        #expect(user.matchedTelegramURL == nil)
        user.matchID = UUID()
        #expect(user.matchedTelegramURL?.absoluteString == "https://t.me/buddy_123")
        for invalid in ["", "ab", "https://t.me/name", "a/b", "buddy%2Fname", "a?b", "имя", "@@name",
                        "someone#anchor", "buddy:pass@example.org", String(repeating: "a", count: 33)] {
            user.telegram = invalid
            #expect(user.matchedTelegramURL == nil)
        }
    }
}
