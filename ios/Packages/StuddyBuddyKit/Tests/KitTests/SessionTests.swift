import Domain
import Foundation
@testable import Networking
import Testing

@Test func simultaneousUploadsShareRefreshAndKeepIdempotencyKeys() async throws {
    let store = TestSessionStore()
    let file = UUID()
    let server = StubServer { request in
        switch request.url?.path {
        case "/api/v1/auth/refresh":
            #expect(request.bearer == nil)
            let refresh = try request.json()["refreshToken"] as? String
            #expect(refresh == "one")
            await Task.yield()
            return .renewed
        case "/api/v1/files":
            if request.bearer == "Bearer first" { return StubReply(401) }
            #expect(request.bearer == "Bearer second")
            return StubReply(201, #"{"id":"\#(file.uuidString)"}"#)
        default:
            return StubReply(404)
        }
    }
    let client = try server.client(store: store)
    _ = try await client.login(email: "a@example.org", password: "example")
    let bytes = Data([1, 2, 3])
    try await withThrowingTaskGroup(of: UUID.self) { group in
        for _ in 1...8 {
            group.addTask { try await client.uploadPhoto(bytes, contentType: "application/pdf") }
        }
        for try await receipt in group { #expect(receipt == file) }
    }
    let requests = await server.requests
    #expect(requests.filter { $0.url?.path == "/api/v1/auth/refresh" }.count == 1)
    let uploads = requests.filter { $0.url?.path == "/api/v1/files" }
    let byKey = Dictionary(grouping: uploads) { $0.value(forHTTPHeaderField: "Idempotency-Key") }
    #expect(byKey.count == 8)
    #expect(byKey[nil] == nil)
    #expect(uploads.count > 8)
    for attempts in byKey.values {
        #expect(attempts.last?.bearer == "Bearer second")
        #expect(attempts.allSatisfy { $0.httpBody == bytes })
        #expect(attempts.allSatisfy { $0.value(forHTTPHeaderField: "X-File-Content-Type") == "application/pdf" })
    }
    let restarted = try server.client(store: store)
    let restored = try await restarted.restore()
    #expect(restored?.emailVerified == true)
    #expect(await server.requests.last?.bearer == "Bearer second")
}

@Test func logoutUsesRotatedRefreshTokenAndClearsStorage() async throws {
    let store = TestSessionStore()
    let server = StubServer { request in
        if request.url?.path == "/api/v1/auth/refresh" { return .renewed }
        #expect(request.url?.path == "/api/v1/auth/logout")
        if request.bearer == "Bearer first" { return StubReply(401) }
        let refresh = try request.json()["refreshToken"] as? String
        #expect(refresh == "two")
        return StubReply(204)
    }
    let client = try server.client(store: store)
    _ = try await client.login(email: "a@example.org", password: "example")
    try await client.logout()
    #expect(await store.read() == nil)
    #expect(try await client.restore() == nil)
}

@Test(arguments: [true, false])
func deniedSessionEmitsExpiryOnceAndStopsRetrying(rejectRefresh: Bool) async throws {
    let store = TestSessionStore()
    let server = StubServer { request in
        if request.url?.path == "/api/v1/auth/refresh" && !rejectRefresh { return .renewed }
        return StubReply(401)
    }
    let client = try server.client(store: store)
    _ = try await client.login(email: "a@example.org", password: "example")
    await confirmation("Expired session") { expired in
        let center = NotificationCenter.default
        let observer = center.addObserver(forName: .buddySessionExpired, object: nil, queue: nil) { note in
            if note.object as? BuddyClient === client { expired() }
        }
        defer { center.removeObserver(observer) }
        await #expect(throws: BuddyError.unauthorized) { try await client.matches() }
    }
    #expect(await store.read() == nil)
    let calls = await server.requests.filter { $0.url?.path == "/api/v1/matches" }
    #expect(calls.count == (rejectRefresh ? 1 : 2))
}

@Test func temporaryRefreshFailureKeepsSessionBoundToItsServer() async throws {
    let store = TestSessionStore()
    let server = StubServer { request in
        if request.url?.path == "/api/v1/auth/refresh" { throw URLError(.timedOut) }
        return StubReply(401)
    }
    let client = try server.client(store: store)
    _ = try await client.login(email: "a@example.org", password: "example")
    let before = await store.read()
    await #expect(throws: BuddyError.offline) { try await client.matches() }
    #expect(await store.read() == before)
    let other = try server.client(store: store, base: "https://other.example.org/api/v1")
    #expect(try await other.restore() == nil)
    #expect(await server.requests.allSatisfy { $0.url?.host == "localhost" })
}
