import Foundation

/// `GET {webAppURL}/api/sports` (Next.js route on Vercel, cached 15 minutes server-side).
public protocol SportsAPIClient: Sendable {
    func fetchSchedule() async throws(APIError) -> SportsSchedule
}

public struct SportsAPI: SportsAPIClient {
    public let webAppURL: URL
    private let session: URLSession

    public init(webAppURL: URL, session: URLSession = .watchTonightAPI) {
        self.webAppURL = webAppURL
        self.session = session
    }

    var endpoint: URL { webAppURL.appending(path: "api/sports", directoryHint: .notDirectory) }

    public func fetchSchedule() async throws(APIError) -> SportsSchedule {
        var request = URLRequest(url: endpoint)
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            let mapped = APIError(transportError: error)
            Log.network.error("GET /api/sports failed: \(String(describing: mapped), privacy: .public)")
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
            return try JSONCoding.decoder().decode(SportsSchedule.self, from: data)
        } catch {
            Log.decoding.error("Sports schedule undecodable: \(String(describing: error), privacy: .public) — \(JSONCoding.snippet(of: data), privacy: .public)")
            throw APIError.decoding(description: String(describing: error), snippet: JSONCoding.snippet(of: data))
        }
    }
}
