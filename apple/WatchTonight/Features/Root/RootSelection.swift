import SwiftUI
import WatchTonightKit

/// `TabView` selection: a primary `AppTab` or a sidebar-only streaming service (UI-SPEC §4 "Services" section).
/// `RawRepresentable` so `@SceneStorage` can persist it per window.
nonisolated enum RootSelection: Hashable, Sendable, RawRepresentable {
    case tab(AppTab)
    case service(StreamingService)

    init?(rawValue: String) {
        if let name = rawValue.split(separator: ":", maxSplits: 1).last, rawValue.hasPrefix("tab:"), let tab = AppTab(rawValue: String(name)) {
            self = .tab(tab)
        } else if rawValue.hasPrefix("service:") {
            self = .service(StreamingService(rawID: String(rawValue.dropFirst("service:".count))))
        } else {
            return nil
        }
    }

    var rawValue: String {
        switch self {
        case .tab(let tab): "tab:\(tab.rawValue)"
        case .service(let service): "service:\(service.rawID)"
        }
    }

    var tab: AppTab? {
        if case .tab(let tab) = self { return tab }
        return nil
    }
}

/// A detail request routed to a specific tab's `DestinationStack` (deep links, `--wt-show`).
struct PendingDetail: Identifiable, Hashable {
    let id = UUID()
    var tab: AppTab
    var request: DetailRequest
}

extension EnvironmentValues {
    @Entry var pendingDetail: PendingDetail?
}
