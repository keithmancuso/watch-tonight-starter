import SwiftUI
import WatchTonightKit

/// visionOS grid behaviour (keyboard navigation, selection ring, type-select). Stub: identity.
struct PlatformGridBehavior: ViewModifier {
    @Binding var selection: Show.ID?
    let shows: [Show]
    let onActivate: (Show) -> Void

    init(selection: Binding<Show.ID?>, shows: [Show], onActivate: @escaping (Show) -> Void) {
        _selection = selection
        self.shows = shows
        self.onActivate = onActivate
    }

    func body(content: Content) -> some View {
        content
    }
}
