import Foundation

public extension URLSession {
    /// API session: 20 s request timeout, default caching, app User-Agent.
    static let watchTonightAPI: URLSession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 20
        config.timeoutIntervalForResource = 60
        config.waitsForConnectivity = false
        config.httpAdditionalHeaders = ["User-Agent": WatchTonightUserAgent.value]
        return URLSession(configuration: config)
    }()
}

public enum WatchTonightUserAgent {
    /// "WatchTonight/2.0 (macOS)"
    public static var value: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
        return "WatchTonight/\(version) (\(platformName))"
    }

    public static var platformName: String {
        #if os(iOS)
        "iOS"
        #elseif os(macOS)
        "macOS"
        #elseif os(tvOS)
        "tvOS"
        #elseif os(visionOS)
        "visionOS"
        #else
        "unknown"
        #endif
    }
}
