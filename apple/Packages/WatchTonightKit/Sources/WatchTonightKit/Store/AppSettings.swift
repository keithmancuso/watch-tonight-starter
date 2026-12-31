import Foundation
import Observation
import SwiftUI

/// The single settings object (D14): `@Observable` with UserDefaults write-through in `didSet`.
/// No `@AppStorage` anywhere reads these keys.
@MainActor @Observable
public final class AppSettings {
    public enum Appearance: String, CaseIterable, Sendable, Identifiable {
        case system, dark, light
        public var id: String { rawValue }
        public var colorScheme: ColorScheme? {
            switch self {
            case .system: nil
            case .dark: .dark
            case .light: .light
            }
        }
        public var displayName: String { rawValue.capitalized }
    }

    public enum PrimaryCardAction: String, CaseIterable, Sendable, Identifiable {
        case details, openApp
        public var id: String { rawValue }
    }

    public enum CardSize: String, CaseIterable, Sendable, Identifiable {
        case small, medium, large
        public var id: String { rawValue }
    }

    public enum ConnectionReport: Sendable, Equatable {
        case ok(showCount: Int, milliseconds: Int)
        case failed(message: String)
    }

    public static let defaultAPIBaseURL = URL(string: "https://your-deployment.convex.site")!
    public static let defaultWebAppURL = URL(string: "https://tv.example.com")!
    public static let defaultRefreshInterval: Duration = .seconds(60)

    @ObservationIgnored private let defaults: UserDefaults

    public var apiBaseURL: URL { didSet { defaults.set(apiBaseURL.absoluteString, forKey: Key.apiBaseURL) } }
    public var webAppURL: URL? { didSet { defaults.set(webAppURL?.absoluteString ?? "", forKey: Key.webAppURL) } }
    public var selectedWatcher: Watcher { didSet { defaults.set(selectedWatcher.rawValue, forKey: Key.selectedWatcher) } }
    public var appearance: Appearance { didSet { defaults.set(appearance.rawValue, forKey: Key.appearance) } }
    /// nil = polling off. Stored as seconds; 0 means off.
    public var refreshInterval: Duration? { didSet { defaults.set(refreshInterval.map(Self.seconds) ?? 0, forKey: Key.refreshInterval) } }
    public var trailersInline: Bool { didSet { defaults.set(trailersInline, forKey: Key.trailersInline) } }
    public var chatEnabled: Bool { didSet { defaults.set(chatEnabled, forKey: Key.chatEnabled) } }
    public var primaryCardAction: PrimaryCardAction { didSet { defaults.set(primaryCardAction.rawValue, forKey: Key.primaryCardAction) } }
    public var cardSize: CardSize { didSet { defaults.set(cardSize.rawValue, forKey: Key.cardSize) } }
    public var showCountsInSidebar: Bool { didSet { defaults.set(showCountsInSidebar, forKey: Key.showCountsInSidebar) } }
    public var dockBadgeEnabled: Bool { didSet { defaults.set(dockBadgeEnabled, forKey: Key.dockBadgeEnabled) } }
    public var dockBadgeAllWatchers: Bool { didSet { defaults.set(dockBadgeAllWatchers, forKey: Key.dockBadgeAllWatchers) } }
    public var useTVAppForAppleTV: Bool { didSet { defaults.set(useTVAppForAppleTV, forKey: Key.useTVAppForAppleTV) } }

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        apiBaseURL = defaults.string(forKey: Key.apiBaseURL).flatMap(Self.validatedBaseURL) ?? Self.defaultAPIBaseURL
        if let raw = defaults.object(forKey: Key.webAppURL) as? String {
            webAppURL = Self.validatedBaseURL(raw)        // "" → nil disables chat
        } else {
            webAppURL = Self.defaultWebAppURL
        }
        selectedWatcher = defaults.string(forKey: Key.selectedWatcher).flatMap(Watcher.init(rawValue:)) ?? .together
        appearance = defaults.string(forKey: Key.appearance).flatMap(Appearance.init(rawValue:)) ?? .system
        if defaults.object(forKey: Key.refreshInterval) == nil {
            refreshInterval = Self.defaultRefreshInterval
        } else {
            let seconds = defaults.double(forKey: Key.refreshInterval)
            refreshInterval = seconds > 0 ? .seconds(seconds) : nil
        }
        trailersInline = defaults.object(forKey: Key.trailersInline) as? Bool ?? true
        chatEnabled = defaults.object(forKey: Key.chatEnabled) as? Bool ?? true
        primaryCardAction = defaults.string(forKey: Key.primaryCardAction).flatMap(PrimaryCardAction.init(rawValue:)) ?? .details
        cardSize = defaults.string(forKey: Key.cardSize).flatMap(CardSize.init(rawValue:)) ?? .medium
        showCountsInSidebar = defaults.object(forKey: Key.showCountsInSidebar) as? Bool ?? false
        dockBadgeEnabled = defaults.object(forKey: Key.dockBadgeEnabled) as? Bool ?? true
        dockBadgeAllWatchers = defaults.object(forKey: Key.dockBadgeAllWatchers) as? Bool ?? false
        useTVAppForAppleTV = defaults.object(forKey: Key.useTVAppForAppleTV) as? Bool ?? true
    }

    public func resetToDefaults() {
        for key in Key.all { defaults.removeObject(forKey: key) }
        apiBaseURL = Self.defaultAPIBaseURL
        webAppURL = Self.defaultWebAppURL
        selectedWatcher = .together
        appearance = .system
        refreshInterval = Self.defaultRefreshInterval
        trailersInline = true
        chatEnabled = true
        primaryCardAction = .details
        cardSize = .medium
        showCountsInSidebar = false
        dockBadgeEnabled = true
        dockBadgeAllWatchers = false
        useTVAppForAppleTV = true
    }

    /// Validates and applies a typed URL string. Returns false (and leaves the value) when invalid.
    @discardableResult
    public func setAPIBaseURL(from text: String) -> Bool {
        guard let url = Self.validatedBaseURL(text) else { return false }
        apiBaseURL = url
        return true
    }

    /// Empty text disables chat (`webAppURL = nil`); otherwise must validate.
    @discardableResult
    public func setWebAppURL(from text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { webAppURL = nil; return true }
        guard let url = Self.validatedBaseURL(trimmed) else { return false }
        webAppURL = url
        return true
    }

    /// http(s) + host, trailing slash stripped; nil otherwise.
    public static func validatedBaseURL(_ text: String) -> URL? {
        var trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        while trimmed.hasSuffix("/") { trimmed.removeLast() }
        guard let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https",
              let host = url.host(), !host.isEmpty else { return nil }
        return url
    }

    /// `GET /shows` against the current base URL → count + latency or an error message.
    public func testConnection() async -> ConnectionReport {
        let api = WatchTonightAPI(baseURL: apiBaseURL)
        let clock = ContinuousClock()
        let start = clock.now
        do {
            let shows = try await api.fetchShows()
            let elapsed = clock.now - start
            return .ok(showCount: shows.count, milliseconds: Int(Self.seconds(elapsed) * 1000))
        } catch {
            return .failed(message: error.errorDescription ?? "Unknown error")
        }
    }

    static func seconds(_ duration: Duration) -> Double {
        Double(duration.components.seconds) + Double(duration.components.attoseconds) / 1e18
    }

    enum Key {
        static let apiBaseURL = "apiBaseURL"
        static let webAppURL = "webAppURL"
        static let selectedWatcher = "selectedWatcher"
        static let appearance = "appearance"
        static let refreshInterval = "refreshInterval"
        static let trailersInline = "trailersInline"
        static let chatEnabled = "chatEnabled"
        static let primaryCardAction = "primaryCardAction"
        static let cardSize = "cardSize"
        static let showCountsInSidebar = "showCountsInSidebar"
        static let dockBadgeEnabled = "dockBadgeEnabled"
        static let dockBadgeAllWatchers = "dockBadgeAllWatchers"
        static let useTVAppForAppleTV = "useTVAppForAppleTV"
        static let all = [apiBaseURL, webAppURL, selectedWatcher, appearance, refreshInterval, trailersInline, chatEnabled,
                          primaryCardAction, cardSize, showCountsInSidebar, dockBadgeEnabled, dockBadgeAllWatchers, useTVAppForAppleTV]
    }
}
