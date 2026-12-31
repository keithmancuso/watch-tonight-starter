import Foundation

/// In-app routes. Parses both the custom scheme and the web app's URLs; prints the custom scheme.
///
/// - `watchtonight://tab/{home|watching|next|sports|movies|news|done|chat|search}`
/// - `watchtonight://show?id=&service=&title=`
/// - `https://tv.example.com/?tab={watching|next|sports|movies|news|done|chat}` (bare root → watching)
/// - `https://tv.example.com/show/{service}/{title}` (id unknown → "")
///
/// Home and Search exist only natively: `?tab=home` / `?tab=search` are rejected and their `webURL` is the
/// web root. The retired swipe deck's `recommended` and What's New's `new` (removed 2026-12-29) are
/// rejected.
public enum AppRoute: Hashable, Sendable {
    case tab(String)
    case show(ShowRef)

    public static let scheme = "watchtonight"
    public static let webHost = "tv.example.com"
    public static let tabNames: Set<String> = ["home", "watching", "next", "sports", "movies", "news", "done", "chat", "search"]
    /// Tabs that exist only in the native apps.
    public static let nativeOnlyTabs: Set<String> = ["home", "search"]

    public init?(url: URL) {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let scheme = components.scheme?.lowercased() else { return nil }
        let host = components.host?.lowercased() ?? ""
        let segments = components.path.split(separator: "/").map(String.init)
        let query = Dictionary(components.queryItems?.compactMap { item in item.value.map { (item.name, $0) } } ?? []) { first, _ in first }

        if scheme == Self.scheme {
            switch host {
            case "tab":
                guard let name = segments.first.flatMap(Self.tabName(from:)) else { return nil }
                self = .tab(name)
            case "show":
                guard let service = query["service"], let title = query["title"], !title.isEmpty else { return nil }
                self = .show(ShowRef(id: query["id"] ?? "", service: service, title: title))
            default:
                return nil
            }
            return
        }

        guard scheme == "https" || scheme == "http", host == Self.webHost || host == "www.\(Self.webHost)" else { return nil }
        if segments.first?.lowercased() == "show" {
            guard segments.count >= 3 else { return nil }
            let title = segments.dropFirst(2).joined(separator: "/")
            self = .show(ShowRef(id: query["id"] ?? "", service: segments[1], title: title))
            return
        }
        if segments.isEmpty {
            if let raw = query["tab"] {
                guard let tab = Self.tabName(from: raw), !Self.nativeOnlyTabs.contains(tab) else { return nil }
                self = .tab(tab)
            } else {
                self = .tab("watching")
            }
            return
        }
        return nil
    }

    /// Canonical app tab name for a user-supplied value; nil when unknown.
    static func tabName(from raw: String) -> String? {
        let name = raw.lowercased()
        return tabNames.contains(name) ? name : nil
    }

    public var url: URL {
        var components = URLComponents()
        components.scheme = Self.scheme
        switch self {
        case .tab(let name):
            components.host = "tab"
            components.path = "/\(name)"
        case .show(let ref):
            components.host = "show"
            components.path = ""
            var items = [URLQueryItem(name: "service", value: ref.service), URLQueryItem(name: "title", value: ref.title)]
            if !ref.id.isEmpty { items.insert(URLQueryItem(name: "id", value: ref.id), at: 0) }
            components.queryItems = items
        }
        return components.url ?? URL(string: "\(Self.scheme)://tab/watching")!
    }

    /// Web app equivalent (same path `ShowRef.webURL` produces). Native-only tabs map to the web root.
    public var webURL: URL {
        switch self {
        case .tab(let name):
            var components = URLComponents()
            components.scheme = "https"
            components.host = Self.webHost
            components.path = "/"
            if !Self.nativeOnlyTabs.contains(name) {
                components.queryItems = [URLQueryItem(name: "tab", value: name)]
            }
            return components.url ?? URL(string: "https://\(Self.webHost)/")!
        case .show(let ref):
            return ref.webURL
        }
    }

    public var tabName: String? {
        if case .tab(let name) = self { return name }
        return nil
    }
}
