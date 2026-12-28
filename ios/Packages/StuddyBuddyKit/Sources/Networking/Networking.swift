import APIClient
import Domain
import Foundation

public struct ReadinessProbe: ServerProbe {
    private let configuration: APIConfiguration
    private let session: URLSession

    public init(configuration: APIConfiguration, session: URLSession = .shared) {
        self.configuration = configuration
        self.session = session
    }

    public func check() async throws {
        let request = URLRequest(url: configuration.readinessURL, cachePolicy: .reloadIgnoringLocalCacheData,
                                 timeoutInterval: 6)
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200,
              try JSONDecoder().decode(Health.self, from: data).status == "ok" else {
            throw URLError(.badServerResponse)
        }
    }

    private struct Health: Decodable {
        let status: String
    }
}
