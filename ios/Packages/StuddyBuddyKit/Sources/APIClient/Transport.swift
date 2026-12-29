import Foundation

/// A replayable request: the body and idempotency key survive a token refresh.
package struct APIRequest: Sendable {
    let path: String
    var method = "GET"
    var query: [URLQueryItem] = []
    var headers: [String: String] = [:]
    var payload: Data?

    package init(_ path: String, query: [URLQueryItem] = []) {
        self.path = path
        self.query = query
    }

    package init(_ path: String, method: String = "POST", body: some Encodable) throws {
        self.path = path
        self.method = method
        headers = ["Content-Type": "application/json"]
        payload = try JSONEncoder().encode(body)
    }

    package init(photo: Data, contentType: String, key: UUID) {
        path = "files"
        method = "POST"
        headers = [
            "Content-Type": "application/octet-stream",
            "X-File-Content-Type": contentType,
            "Idempotency-Key": key.uuidString
        ]
        payload = photo
    }

    func request(base: URL, accessToken: String?) throws -> URLRequest {
        guard var parts = URLComponents(url: base.appending(path: path), resolvingAgainstBaseURL: false) else {
            throw URLError(.badURL)
        }
        if !query.isEmpty {
            parts.queryItems = query
            // ASP.NET interprets an unescaped '+' as a space (e.g. the subject "C++").
            parts.percentEncodedQuery = parts.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        }
        guard let url = parts.url else { throw URLError(.badURL) }
        var result = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 30)
        result.httpMethod = method
        result.httpBody = payload
        result.httpShouldHandleCookies = false
        result.allHTTPHeaderFields = headers
        result.setValue("no-store", forHTTPHeaderField: "Cache-Control")
        if let accessToken {
            result.setValue("Bearer " + accessToken, forHTTPHeaderField: "Authorization")
        }
        return result
    }
}

package struct APIResponse: Sendable {
    package let status: Int
    package let data: Data
}

package struct APITransport: Sendable {
    package typealias Perform = @Sendable (URLRequest) async throws -> (Data, URLResponse)
    package let configuration: APIConfiguration
    private let perform: Perform

    package init(configuration: APIConfiguration, session: URLSession) {
        self.init(configuration: configuration) { request in
            try await session.data(for: request, delegate: NoRedirect())
        }
    }

    package init(configuration: APIConfiguration, perform: @escaping Perform) {
        self.configuration = configuration
        self.perform = perform
    }

    package func send(_ endpoint: APIRequest, accessToken: String? = nil) async throws -> APIResponse {
        let request = try endpoint.request(base: configuration.baseURL, accessToken: accessToken)
        let (data, response) = try await perform(request)
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        return APIResponse(status: http.statusCode, data: data)
    }
}

// A 307 could otherwise forward a password or refresh token in the request body.
private final class NoRedirect: NSObject, URLSessionTaskDelegate {
    func urlSession(
        _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }
}
