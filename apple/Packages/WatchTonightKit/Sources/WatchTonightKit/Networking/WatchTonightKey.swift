import Foundation

/// The API key the Watch Tonight server asks for. A build gets it from the `WT_API_KEY` build setting (Info.plist's
/// `WTAPIKey`): `xcodebuild … WT_API_KEY="$(cat ~/.watch-tonight/api-key)"`. The app remembers it, so a later build
/// made without the setting keeps working.
public enum WatchTonightKey {
    static let infoKey = "WTAPIKey"
    static let savedKey = "watchTonightAPIKey"

    public static var current: String? {
        resolve(built: Bundle.main.object(forInfoDictionaryKey: infoKey) as? String, defaults: .standard)
    }

    static func resolve(built: String?, defaults: UserDefaults) -> String? {
        if let built, !built.isEmpty, !built.hasPrefix("$(") {
            if defaults.string(forKey: savedKey) != built { defaults.set(built, forKey: savedKey) }
            return built
        }
        return defaults.string(forKey: savedKey)
    }
}

extension URLRequest {
    /// For requests to the Watch Tonight server and website only, never another address.
    mutating func addWatchTonightKey(_ key: String? = WatchTonightKey.current) {
        guard let key, !key.isEmpty else { return }
        setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
    }
}
