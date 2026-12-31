import SwiftUI
import WatchTonightKit

/// Opens show detail over an ordered list. Installed by each tab's `DestinationStack`; the default is a no-op
/// so previews and detached views compile. Feature code calls `openDetail(DetailRequest(shows:current:))`.
struct OpenDetailAction {
    var handler: @MainActor (DetailRequest) -> Void = { _ in }

    func callAsFunction(_ request: DetailRequest) {
        handler(request)
    }

    /// Convenience: present `show` over `sequence` (falls back to a single-item list when the show is absent).
    func callAsFunction(_ show: Show, in sequence: [Show]) {
        let list = sequence.contains { $0.id == show.id } ? sequence : [show]
        handler(DetailRequest(shows: list, current: show))
    }
}

/// Asks to remove a show from Watch Tonight. Installed by each tab's `DestinationStack`, which confirms first;
/// the default is a no-op.
struct RemoveShowAction {
    var handler: @MainActor (Show) -> Void = { _ in }

    func callAsFunction(_ show: Show) {
        handler(show)
    }
}

/// Per-scene actions published for keyboard commands (iPad hardware shortcuts, macOS menu bar).
struct SceneActions: Equatable {
    var selectTab: @MainActor (AppTab) -> Void
    var availableTabs: Set<AppTab>
    var refresh: @MainActor () -> Void

    static func == (lhs: Self, rhs: Self) -> Bool { lhs.availableTabs == rhs.availableTabs }
}

extension EnvironmentValues {
    /// ADDED(ios-shell-and-lists): detail presentation request for the enclosing tab.
    @Entry var openDetail = OpenDetailAction()
    /// ADDED(ios-shell-and-lists): the tab whose `DestinationStack` encloses this view (nil outside a tab).
    @Entry var destinationTab: AppTab?
    /// Remove from Watch Tonight… in the shared show menu (confirmed by the enclosing `DestinationStack`).
    @Entry var removeShow = RemoveShowAction()
}

extension FocusedValues {
    /// ADDED(ios-shell-and-lists): tab switching + refresh for the focused scene (⌘1–5, ⌘R).
    @Entry var sceneActions: SceneActions?
}
