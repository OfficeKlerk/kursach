import APIClient
import Domain
import Foundation

private struct TokenPair: Codable, Sendable {
    let accessToken: String
    let refreshToken: String

    init(response: APIResponse) throws {
        self = try response.decoded(Self.self)
        guard !accessToken.isEmpty, !refreshToken.isEmpty else { throw BuddyError.badResponse }
    }
}

private struct SavedSession: Codable {
    let server: URL
    let tokens: TokenPair
}

/// One client per app session. Requests from an old account must not cross a logout or a new login.
public actor BuddyClient: BuddyService {
    let transport: APITransport
    private let server: URL
    private let store: any SessionStore
    private var tokens: TokenPair?
    private var generation = UUID()
    private var rotation: Task<TokenPair, Error>?

    public init(configuration: APIConfiguration, store: any SessionStore, session: URLSession = .shared) {
        self.init(transport: APITransport(configuration: configuration, session: session), store: store)
    }

    init(transport: APITransport, store: any SessionStore) {
        self.transport = transport
        self.server = transport.configuration.baseURL
        self.store = store
    }

    public func restore() async throws -> BuddyProfile? {
        if tokens == nil {
            let previous = generation
            let data: Data?
            do {
                data = try await store.read()
            } catch {
                throw BuddyError.storage
            }
            guard previous == generation else { throw CancellationError() }
            guard let data else { return nil }
            guard let saved = try? JSONDecoder().decode(SavedSession.self, from: data), saved.server == server else {
                try await clear()
                return nil
            }
            if tokens == nil { tokens = saved.tokens }
        }
        do {
            return try await initialProfile()
        } catch BuddyError.unauthorized {
            return nil
        }
    }

    func signIn(_ request: APIRequest) async throws -> BuddyProfile {
        let previous = generation
        let pair = try await TokenPair(response: transport.execute(request))
        try Task.checkCancellation()
        guard previous == generation else { throw CancellationError() }
        invalidate()
        try await save(pair)
        // The confirmation code is consumed. Retrying /me must not repeat the sign-in request.
        do {
            return try await initialProfile()
        } catch is CancellationError {
            throw CancellationError()
        } catch BuddyError.unauthorized {
            throw BuddyError.unauthorized
        } catch {
            throw BuddyError.profileUnavailable
        }
    }

    private func initialProfile() async throws -> BuddyProfile {
        let response = try await authenticated(notifyExpiry: false) { _ in APIRequest("me") }
        return try response.decoded(ProfileRecord.self).profile
    }

    public func logout() async throws {
        let previous = generation
        if tokens != nil {
            do {
                let response = try await authenticated(notifyExpiry: false) { pair in
                    try APIRequest("auth/logout", body: ["refreshToken": pair.refreshToken])
                }
                _ = try response.checked()
            } catch BuddyError.unauthorized {
                // Both credentials have already been revoked.
                return
            } catch {
                if generation == previous { try await clear() }
                throw error
            }
        }
        if generation == previous { try await clear() }
    }

    func authorized(_ request: APIRequest) async throws -> APIResponse {
        try await authenticated(notifyExpiry: true) { _ in request }
    }

    private func authenticated(
        notifyExpiry: Bool, _ request: (TokenPair) throws -> APIRequest
    ) async throws -> APIResponse {
        guard let original = tokens else { throw BuddyError.unauthorized }
        let previous = generation
        let first = try await transport.execute(request(original), token: original.accessToken)
        guard previous == generation else { throw CancellationError() }
        guard first.status == 401 else { return first }
        let pair = try await renew(original, notifyExpiry: notifyExpiry)
        guard previous == generation else { throw CancellationError() }
        let retry = try await transport.execute(request(pair), token: pair.accessToken)
        guard previous == generation else { throw CancellationError() }
        if retry.status == 401 {
            if tokens?.accessToken == pair.accessToken { try await expire(notify: notifyExpiry) }
            throw BuddyError.unauthorized
        }
        return retry
    }

    private func renew(_ old: TokenPair, notifyExpiry: Bool) async throws -> TokenPair {
        guard let tokens else { throw BuddyError.unauthorized }
        // A slow 401 may arrive after another request has already rotated the pair.
        if tokens.accessToken != old.accessToken { return tokens }
        if let rotation { return try await rotation.value }
        let previous = generation
        let task = Task {
            let request = try APIRequest("auth/refresh", body: ["refreshToken": old.refreshToken])
            let response = try await transport.execute(request)
            guard previous == generation else { throw CancellationError() }
            if response.status == 401 || response.status == 400 {
                try await expire(notify: notifyExpiry)
                throw BuddyError.unauthorized
            }
            let pair = try TokenPair(response: response)
            try await save(pair)
            return pair
        }
        rotation = task
        defer { if previous == generation { rotation = nil } }
        return try await task.value
    }

    private func invalidate() {
        generation = UUID()
        rotation?.cancel()
        rotation = nil
        tokens = nil
    }

    private func expire(notify: Bool) async throws {
        try await clear()
        if notify && tokens == nil {
            await MainActor.run {
                NotificationCenter.default.post(name: .buddySessionExpired, object: self)
            }
        }
    }

    func clear() async throws {
        invalidate()
        do {
            try await store.set(nil)
        } catch {
            throw BuddyError.storage
        }
    }

    private func save(_ pair: TokenPair) async throws {
        let previous = generation
        let data = try JSONEncoder().encode(SavedSession(server: server, tokens: pair))
        do {
            try await store.set(data)
        } catch {
            if previous == generation { invalidate() }
            throw BuddyError.storage
        }
        guard previous == generation else { throw CancellationError() }
        tokens = pair
    }
}
