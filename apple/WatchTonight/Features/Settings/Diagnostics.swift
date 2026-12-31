import Foundation
import WatchTonightKit

/// Version / OS / host / cache-size text behind About's "Copy Diagnostics".
enum Diagnostics {
    static let authorURL = URL(string: "https://example.com")!

    /// "1.0 (12)"
    static var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "—"
        let build = info?["CFBundleVersion"] as? String ?? "—"
        return "\(short) (\(build))"
    }

    static func text(settings: AppSettings, imageCacheBytes: Int?) -> String {
        let os = ProcessInfo.processInfo.operatingSystemVersionString
        let cache = imageCacheBytes.map(Formatting.bytes) ?? "unknown"
        return """
        Watch Tonight \(version)
        OS: \(os)
        API host: \(settings.apiBaseURL.host() ?? settings.apiBaseURL.absoluteString)
        Web app: \(settings.webAppURL?.absoluteString ?? "off")
        Watcher: \(settings.selectedWatcher.displayName)
        Image cache: \(cache)
        """
    }
}
