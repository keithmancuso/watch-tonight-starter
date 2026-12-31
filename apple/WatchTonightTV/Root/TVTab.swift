import SwiftUI
import WatchTonightKit

/// tvOS destinations (UI-SPEC §2, D21, trimmed to fit the 1080p top bar):
/// Watching · Sports · Movies · News · Next · Profile (icon: Who's Watching + Settings). No chat on tvOS (D27).
/// News (2026-11-22) was a tile on New until What's New was removed on 2026-12-29; it is its own tab now. Search and
/// Done were removed on 2026-11-22 (Alex doesn't use them on the TV); a completed show routed from a deep link opens
/// its detail over Watching.
nonisolated enum TVTab: String, CaseIterable, Hashable, Sendable {
    case watching, sports, movies, news, next, profile

    var title: LocalizedStringKey {
        switch self {
        case .watching: "Watching"
        case .next: "Next"
        case .sports: "Sports"
        case .movies: "Movies"
        case .news: "News"
        case .profile: "Profile"
        }
    }

    var systemImage: String {
        switch self {
        case .watching: "play.circle"
        case .next: "text.badge.plus"
        case .sports: "sportscourt"
        case .movies: "film"
        case .news: "newspaper"
        case .profile: "person.crop.circle"
        }
    }

    var listTab: ListTab? {
        switch self {
        case .watching: .watching
        case .next: .next
        default: nil
        }
    }

    init(listTab: ListTab) {
        switch listTab {
        case .watching, .done: self = .watching
        case .next: self = .next
        }
    }
}
