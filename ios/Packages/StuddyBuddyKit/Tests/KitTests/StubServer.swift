import APIClient
import Domain
import Foundation
@testable import Networking
import Testing

actor TestSessionStore: SessionStore {
    private var data: Data?

    func read() -> Data? { data }
    func set(_ value: Data?) { data = value }
}

struct StubReply: Sendable {
    let status: Int
    let body: String

    init(_ status: Int, _ body: String = "") {
        self.status = status
        self.body = body
    }

    static let login = StubReply(200, #"{"accessToken":"first","refreshToken":"one"}"#)
    static let renewed = StubReply(200, #"{"accessToken":"second","refreshToken":"two"}"#)
    static let profile = StubReply(200, """
    {"id":"782CE648-BA8E-4AB8-A40E-55282B83AF4F","email":"a@example.org","emailVerified":true}
    """)
}

/// Observe final requests after serialization, without sockets or mutable global URLProtocol handlers.
actor StubServer {
    private(set) var requests: [URLRequest] = []
    private let handler: @Sendable (URLRequest) async throws -> StubReply

    init(handler: @escaping @Sendable (URLRequest) async throws -> StubReply) {
        self.handler = handler
    }

    nonisolated func client(store: any SessionStore = TestSessionStore(),
                            base: String = "https://localhost/api/v1") throws -> BuddyClient {
        let config = try #require(APIConfiguration(baseURL: base))
        let transport = APITransport(configuration: config) { request in
            try await self.respond(to: request)
        }
        return BuddyClient(transport: transport, store: store)
    }

    private func respond(to request: URLRequest) async throws -> (Data, URLResponse) {
        let url = try #require(request.url)
        requests.append(request)
        let reply: StubReply
        switch url.path {
        case "/api/v1/auth/login": reply = .login
        case "/api/v1/me": reply = .profile
        default: reply = try await handler(request)
        }
        let http = HTTPURLResponse(url: url, statusCode: reply.status, httpVersion: nil, headerFields: nil)
        return (Data(reply.body.utf8), try #require(http))
    }
}

extension URLRequest {
    var bearer: String? { value(forHTTPHeaderField: "Authorization") }

    func json() throws -> [String: Any] {
        let data = try #require(httpBody)
        let object = try JSONSerialization.jsonObject(with: data)
        return try #require(object as? [String: Any])
    }
}
