import SwiftUI
import WatchTonightKit

/// Context of the show currently focused in a grid, pager, or detail view (published with `.focusedSceneValue`).
struct FocusedShowContext: Equatable {
    var show: Show
    var open: () -> Void

    /// Equality by show only: closures are recreated on every render and must not count as a change
    /// (a focused value that "changes" each render re-renders every reader, which can loop).
    static func == (lhs: Self, rhs: Self) -> Bool { lhs.show == rhs.show }
}

/// Previous/next paging inside the detail pager.
struct DetailNavigationActions: Equatable {
    var previous: (() -> Void)?
    var next: (() -> Void)?

    static func == (lhs: Self, rhs: Self) -> Bool {
        (lhs.previous != nil) == (rhs.previous != nil) && (lhs.next != nil) == (rhs.next != nil)
    }
}

/// Composer actions of the key-focused chat surface (published with `.focusedValue`).
struct ChatActions: Equatable {
    var send: () -> Void
    var stop: () -> Void
    var clear: () -> Void
    var canSend: Bool
    var isBusy: Bool

    static func == (lhs: Self, rhs: Self) -> Bool { lhs.canSend == rhs.canSend && lhs.isBusy == rhs.isBusy }
}

extension FocusedValues {
    @Entry var focusedShow: FocusedShowContext?
    @Entry var detailNavigation: DetailNavigationActions?
    @Entry var chatActions: ChatActions?
    @Entry var gridSelection: Show.ID?
}
