import Foundation

public extension URLSession {
    /// Artwork session: 32 MB / 256 MB `URLCache` under `Caches/WatchTonight/Images`, browser-like
    /// `Accept` + Safari-style User-Agent (some CDNs serve 403 to unknown agents), 15 s request timeout.
    static let watchTonightImages: URLSession = {
        let config = URLSessionConfiguration.default
        config.urlCache = URLCache(
            memoryCapacity: 32 << 20,
            diskCapacity: 256 << 20,
            directory: FileLocations.imageCacheDirectory
        )
        config.requestCachePolicy = .returnCacheDataElseLoad
        config.timeoutIntervalForRequest = 15
        config.timeoutIntervalForResource = 60
        config.httpMaximumConnectionsPerHost = 6
        config.httpAdditionalHeaders = [
            "Accept": ImageRequestHeaders.accept,
            "User-Agent": ImageRequestHeaders.userAgent,
        ]
        return URLSession(configuration: config)
    }()
}

/// Header values for artwork requests (also applied per-request so test sessions see them).
public enum ImageRequestHeaders {
    public static let accept = "image/avif,image/webp,image/apng,image/*,*/*;q=0.8"

    /// Safari-like UA per platform (§3.8).
    public static var userAgent: String {
        #if os(iOS)
        "Mozilla/5.0 (iPhone; CPU iPhone OS 26_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Mobile/15E148 Safari/604.1"
        #elseif os(tvOS)
        "Mozilla/5.0 (Apple TV; CPU OS 26_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15"
        #elseif os(visionOS)
        "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15 visionOS"
        #else
        "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15"
        #endif
    }

    public static func apply(to request: inout URLRequest) {
        request.setValue(accept, forHTTPHeaderField: "Accept")
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
    }
}
