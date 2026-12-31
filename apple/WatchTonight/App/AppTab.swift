import SwiftUI
import WatchTonightKit

/// Top-level destinations (UI-SPEC §2). `search` is the system search tab; `chat` is hidden on compact iPhone.
/// `sports` lists upcoming games from the web app's `/api/sports` (added 2026-11-13). What's New (raw `new`, added
/// 2026-11-14) was removed on 2026-12-29.
/// `movies` lists recent movies whose Apple TV rental has dropped to a normal price (added 2026-11-14).
/// `news` plays the daily narrated Top Story video (added 2026-11-22).
/// `home` (Continue Watching + Up Next trays) replaces `watching` and `next` on compact width; the two grid tabs
/// remain the regular-width (iPad / Mac / visionOS) layout.
/// 2026-12-29: the iPhone follows the Frame TV app — Watching (home) · Sports · Movies · News, with a TV, a
/// basketball, an old film projector and a newspaper for icons. Done is a link at the bottom of Watching there.
/// 2026-12-30: that first tab is now labelled Home with a house icon, as on the Frame TV app.
nonisolated enum AppTab: String, CaseIterable, Codable, Hashable, Sendable {
    case search
    case home, watching, next, sports, movies, news, done, chat

    var title: LocalizedStringKey {
        switch self {
        case .search: "Search"
        case .home: "Home"
        case .watching: "Watching"
        case .next: "Next"
        case .sports: "Sports"
        case .movies: "Movies"
        case .news: "News"
        case .done: "Done"
        case .chat: "Chat"
        }
    }

    var systemImage: String {
        switch self {
        case .search: "magnifyingglass"
        case .home: "house"
        case .watching: "tv"
        case .next: "text.badge.plus"
        case .sports: "basketball"
        case .movies: "film"
        case .news: "newspaper"
        case .done: "checkmark.circle"
        case .chat: "bubble.left.and.bubble.right"
        }
    }

    /// Tab bar / sidebar icon: the asset projector for Movies (no SF Symbol is an old film projector), else the symbol.
    var icon: Image {
        self == .movies ? Image("TabProjector") : Image(systemName: systemImage)
    }

    /// The Kit list tab backing this destination (nil for Search/Chat; Home spans `watching` and `next`).
    var listTab: ListTab? {
        switch self {
        case .watching: .watching
        case .next: .next
        case .done: .done
        case .search, .home, .sports, .movies, .news, .chat: nil
        }
    }

    /// Tabs offered at each width class, in tab-bar order. Compact: Search · Watching (home) · Sports · Movies · News,
    /// as on the Frame TV app (Done is a link at the bottom of Watching); regular: Search · Watching · Sports · Movies · News · Next · Done (Chat is appended
    /// by the root when available).
    static func primaryTabs(compact: Bool) -> [AppTab] {
        compact ? [.home, .sports, .movies, .news] : [.watching, .sports, .movies, .news, .next, .done]
    }

    /// The View menu's tab commands, in tab-bar order (⌘1–⌘7).
    static let commandTabs: [AppTab] = [.watching, .sports, .movies, .news, .next, .done, .chat]

    /// The tab that hosts this destination at the given width (`watching`/`next`/`done` fold into `home` on compact;
    /// `home` unfolds to `watching` on regular).
    func resolved(compact: Bool) -> AppTab {
        switch (self, compact) {
        case (.watching, true), (.next, true), (.done, true): .home
        case (.home, false): .watching
        default: self
        }
    }

    /// Stable identifier for `TabViewCustomization` (`wt.tab.<id>`).
    var customizationID: String { "wt.tab.\(rawValue)" }

    /// ⌘1–⌘7 follow the regular-width tab bar (2026-12-29): Watching, Sports, Movies, News, Next, Done, Chat.
    var keyboardShortcut: KeyEquivalent? {
        switch self {
        case .watching: "1"
        case .sports: "2"
        case .movies: "3"
        case .news: "4"
        case .next: "5"
        case .done: "6"
        case .chat: "7"
        case .search, .home: nil
        }
    }

    init(listTab: ListTab) {
        switch listTab {
        case .watching: self = .watching
        case .next: self = .next
        case .done: self = .done
        }
    }
}
