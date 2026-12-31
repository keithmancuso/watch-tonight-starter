import Foundation

public extension URLSession {
    /// Chat session: 120 s request timeout, 300 s resource timeout, no caching (event streams must not be cached).
    static let watchTonightChat: URLSession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 120
        config.timeoutIntervalForResource = 300
        config.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        config.urlCache = nil
        config.waitsForConnectivity = false
        config.httpAdditionalHeaders = ["User-Agent": WatchTonightUserAgent.value]
        return URLSession(configuration: config)
    }()
}
