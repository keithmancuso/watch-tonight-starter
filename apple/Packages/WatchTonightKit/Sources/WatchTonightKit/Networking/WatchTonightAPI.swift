import Foundation

/// Convex HTTP client: `GET {base}/shows`, `GET {base}/service-meta`, `POST {base}/update-shows`.
public struct WatchTonightAPI: WatchTonightAPIClient {
    public let baseURL: URL
    private let session: URLSession

    public init(baseURL: URL, session: URLSession = .watchTonightAPI) {
        self.baseURL = baseURL
        self.session = session
    }

    public func fetchShows() async throws(APIError) -> [Show] {
        let data = try await get("shows")
        return try decodeArray(Show.self, from: data)
    }

    public func fetchServiceMeta() async throws(APIError) -> [ServiceMetaRecord] {
        let data = try await get("service-meta")
        return try decodeArray(ServiceMetaRecord.self, from: data)
    }

    public func patchShows(_ patches: [ShowPatch]) async throws(APIError) {
        var request = URLRequest(url: endpoint("update-shows"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        do {
            request.httpBody = try JSONCoding.encoder().encode(ShowPatchRequest(patches: patches))
        } catch {
            Log.decoding.error("Couldn't encode patch: \(String(describing: error), privacy: .public)")
            throw APIError.decoding(description: "Couldn't encode patch: \(error.localizedDescription)", snippet: "")
        }
        _ = try await perform(request)
    }

    public func deleteShow(_ show: Show) async throws(APIError) {
        var request = URLRequest(url: endpoint("delete-show"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        do {
            request.httpBody = try JSONCoding.encoder().encode(DeleteShowRequest(title: show.title, service: show.service))
        } catch {
            throw APIError.decoding(description: "Couldn't encode delete: \(error.localizedDescription)", snippet: "")
        }
        _ = try await perform(request)
    }

    // MARK: - Internals

    func endpoint(_ path: String) -> URL {
        baseURL.appending(path: path, directoryHint: .notDirectory)
    }

    private func get(_ path: String) async throws(APIError) -> Data {
        var request = URLRequest(url: endpoint(path))
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        return try await perform(request)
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
        switch http.statusCode {
        case 200..<300:
            return data
        case 404:
            throw APIError.notFound
        default:
            let message = JSONCoding.errorMessage(from: data)
            Log.network.error("HTTP \(http.statusCode) for \(request.url?.path() ?? "", privacy: .public): \(message ?? JSONCoding.snippet(of: data), privacy: .public)")
            throw APIError.httpStatus(http.statusCode, message: message)
        }
    }

    private func decodeArray<Value: Decodable & Sendable>(_ type: Value.Type, from data: Data) throws(APIError) -> [Value] {
        do {
            return try LenientArray.decode(type, from: data)
        } catch let error as APIError {
            Log.decoding.error("\(String(describing: Value.self), privacy: .public) response rejected: \(String(describing: error), privacy: .public)")
            throw error
        } catch {
            Log.decoding.error("\(String(describing: Value.self), privacy: .public) response undecodable: \(String(describing: error), privacy: .public) — \(JSONCoding.snippet(of: data), privacy: .public)")
            throw APIError.decoding(description: String(describing: error), snippet: JSONCoding.snippet(of: data))
        }
    }
}
