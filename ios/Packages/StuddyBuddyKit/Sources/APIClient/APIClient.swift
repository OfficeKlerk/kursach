import Foundation

public struct APIConfiguration: Sendable {
    public let baseURL: URL
    public let readinessURL: URL

    public init?(baseURL: String) {
        guard var parts = URLComponents(string: baseURL), parts.scheme == "https",
              let host = parts.host, !host.isEmpty, !host.hasSuffix(".invalid"),
              parts.user == nil, parts.password == nil, parts.query == nil, parts.fragment == nil,
              parts.path == "/api/v1", let base = parts.url else { return nil }
        self.baseURL = base
        parts.path = "/health/ready"
        guard let readiness = parts.url else { return nil }
        self.readinessURL = readiness
    }
}
