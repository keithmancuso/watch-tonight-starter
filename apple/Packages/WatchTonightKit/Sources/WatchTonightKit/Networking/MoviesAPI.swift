import Foundation

/// Movies on Convex: `GET {apiBase}/movies` and `POST {apiBase}/movies/dismiss` ("Not for me").
public protocol MoviesAPIClient: Sendable {
    func fetchMovies() async throws(APIError) -> MovieList
    func dismiss(jwId: String) async throws(APIError)
}

public struct MoviesAPI: MoviesAPIClient {
    public let baseURL: URL
    private let session: URLSession

    public init(baseURL: URL, session: URLSession = .watchTonightAPI) {
        self.baseURL = baseURL
        self.session = session
    }

    public func fetchMovies() async throws(APIError) -> MovieList {
        var request = URLRequest(url: baseURL.appending(path: "movies", directoryHint: .notDirectory))
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let data = try await perform(request)
        do {
            return try JSONCoding.decoder().decode(MovieList.self, from: data)
        } catch {
            Log.decoding.error("Movies undecodable: \(String(describing: error), privacy: .public) — \(JSONCoding.snippet(of: data), privacy: .public)")
            throw APIError.decoding(description: String(describing: error), snippet: JSONCoding.snippet(of: data))
        }
    }

    public func dismiss(jwId: String) async throws(APIError) {
        var request = URLRequest(url: baseURL.appending(path: "movies/dismiss", directoryHint: .notDirectory))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        do {
            request.httpBody = try JSONSerialization.data(withJSONObject: ["jwId": jwId, "dismissed": true])
        } catch {
            throw APIError.decoding(description: "Couldn't encode request: \(error.localizedDescription)", snippet: "")
        }
        _ = try await perform(request)
    }

    private func perform(_ request: URLRequest) async throws(APIError) -> Data {
        var request = request
        request.addWatchTonightKey()
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            let mapped = APIError(transportError: error)
            Log.network.error("\(request.httpMethod ?? "GET", privacy: .public) \(request.url?.path() ?? "", privacy: .public) failed: \(String(describing: mapped), privacy: .public)")
            throw mapped
        }
        guard let http = response as? HTTPURLResponse else {
            throw APIError.transport(code: -1, description: "Not an HTTP response.")
        }
        guard (200..<300).contains(http.statusCode) else {
            if http.statusCode == 404 { throw APIError.notFound }
            throw APIError.httpStatus(http.statusCode, message: JSONCoding.errorMessage(from: data))
        }
        return data
    }
}
