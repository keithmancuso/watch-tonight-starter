import Foundation

/// YouTube on Convex: `GET {apiBase}/youtube` (newest uploads from Alex's subscriptions).
public protocol YouTubeAPIClient: Sendable {
    func fetchYouTube() async throws(APIError) -> YouTubeFeed
}

public struct YouTubeAPI: YouTubeAPIClient {
    public let baseURL: URL
    private let session: URLSession

    public init(baseURL: URL, session: URLSession = .watchTonightAPI) {
        self.baseURL = baseURL
        self.session = session
    }

    public func fetchYouTube() async throws(APIError) -> YouTubeFeed {
        var components = URLComponents(url: baseURL.appending(path: "youtube", directoryHint: .notDirectory), resolvingAgainstBaseURL: false)
        components?.queryItems = [URLQueryItem(name: "limit", value: "30")]
        var request = URLRequest(url: components?.url ?? baseURL.appending(path: "youtube"))
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.addWatchTonightKey()
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            let mapped = APIError(transportError: error)
            Log.network.error("GET /youtube failed: \(String(describing: mapped), privacy: .public)")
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
            return try JSONCoding.decoder().decode(YouTubeFeed.self, from: data)
        } catch {
            Log.decoding.error("YouTube undecodable: \(String(describing: error), privacy: .public) — \(JSONCoding.snippet(of: data), privacy: .public)")
            throw APIError.decoding(description: String(describing: error), snippet: JSONCoding.snippet(of: data))
        }
    }
}
