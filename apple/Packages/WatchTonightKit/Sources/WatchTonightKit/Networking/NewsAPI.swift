import Foundation

/// News on Convex: `GET {apiBase}/news` (the daily narrated Top Story videos).
public protocol NewsAPIClient: Sendable {
    func fetchNews() async throws(APIError) -> NewsFeed
}

public struct NewsAPI: NewsAPIClient {
    public let baseURL: URL
    private let session: URLSession

    public init(baseURL: URL, session: URLSession = .watchTonightAPI) {
        self.baseURL = baseURL
        self.session = session
    }

    public func fetchNews() async throws(APIError) -> NewsFeed {
        var request = URLRequest(url: baseURL.appending(path: "news", directoryHint: .notDirectory))
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.addWatchTonightKey()
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            let mapped = APIError(transportError: error)
            Log.network.error("GET /news failed: \(String(describing: mapped), privacy: .public)")
            throw mapped
        }
        guard let http = response as? HTTPURLResponse else {
            throw APIError.transport(code: -1, description: "Not an HTTP response.")
        }
        guard (200..<300).contains(http.statusCode) else {
            if http.statusCode == 404 { throw APIError.notFound }
            throw APIError.httpStatus(http.statusCode, message: JSONCoding.errorMessage(from: data))
        }
        do {
            return try JSONCoding.decoder().decode(NewsFeed.self, from: data)
        } catch {
            Log.decoding.error("News undecodable: \(String(describing: error), privacy: .public) — \(JSONCoding.snippet(of: data), privacy: .public)")
            throw APIError.decoding(description: String(describing: error), snippet: JSONCoding.snippet(of: data))
        }
    }
}
