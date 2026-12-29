import Foundation

public protocol FeatureRoute: Hashable, Sendable {}

public enum RootRoute: Equatable, Sendable {
    case signIn, onboarding, home

    public init(hasSession: Bool, hasProfile: Bool) {
        guard hasSession else {
            self = .signIn
            return
        }
        self = hasProfile ? .home : .onboarding
    }
}

public protocol ServerProbe: Sendable {
    func check() async throws
}

public protocol SessionStore: Sendable {
    func read() async throws -> Data?
    func set(_ value: Data?) async throws
}
