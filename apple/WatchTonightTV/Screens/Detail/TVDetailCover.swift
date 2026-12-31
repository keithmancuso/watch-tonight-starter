import SwiftUI
import WatchTonightKit

/// Presents `TVDetailScreen` as a full-screen cover with the zoom transition from the selected card.
/// SPEC-DEVIATION: UI-SPEC §9 implies a `NavigationStack` push; on tvOS 26.4 programmatic pushes inside a
/// `TabView` rendered a blank destination ("Unbalanced calls to begin/end appearance transitions"), so the
/// detail is a cover — Back dismisses it exactly like a pop.
struct TVDetailCover: ViewModifier {
    @Binding var route: TVDetailRoute?
    let zoom: Namespace.ID
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.fullScreenCover(item: $route) { route in
            TVDetailScreen(route: route)
                .wtWindowCanvas()
                .claudeBarHost(inCover: true)
                .modifier(ZoomIfAllowed(sourceID: route.current, zoom: zoom, reduceMotion: reduceMotion))
        }
    }

    private struct ZoomIfAllowed: ViewModifier {
        let sourceID: Show.ID
        let zoom: Namespace.ID
        let reduceMotion: Bool

        func body(content: Content) -> some View {
            if reduceMotion {
                content.navigationTransition(.automatic)
            } else {
                content.wtZoomTransition(sourceID: sourceID, in: zoom)
            }
        }
    }
}

extension View {
    func tvDetailCover(_ route: Binding<TVDetailRoute?>, zoom: Namespace.ID) -> some View {
        modifier(TVDetailCover(route: route, zoom: zoom))
    }
}
