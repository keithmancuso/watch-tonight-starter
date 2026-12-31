import SwiftUI
import WatchTonightKit

/// macOS card chrome (UI-SPEC §8): hover lift (scale 1.02 + shadow; Reduce Motion: shadow only), suppressed
/// while the window is inactive. Reports its bounds and clicks to the enclosing `PlatformGridBehavior` so the
/// grid can select on click and draw the selection ring — the card itself never knows about selection.
struct PlatformCardChrome: ViewModifier {
    @State private var cardID = UUID()
    @State private var isHovering = false
    @Environment(\.appearsActive) private var appearsActive
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.macGridCardEvents) private var gridEvents

    init() {}

    func body(content: Content) -> some View {
        content
            .scaleEffect(isHovering && !reduceMotion ? 1.02 : 1)
            .shadow(color: .black.opacity(isHovering ? 0.35 : 0), radius: isHovering ? 12 : 0, y: isHovering ? 4 : 0)
            .animation(WTMotion.resolved(WTMotion.hover, reduceMotion: reduceMotion), value: isHovering)
            .onHover { hovering in isHovering = hovering && appearsActive }
            .onChange(of: appearsActive) { _, active in
                if !active { isHovering = false }
            }
            .anchorPreference(key: MacCardAnchorKey.self, value: .bounds) { [cardID: $0] }
            .simultaneousGesture(TapGesture().onEnded { gridEvents.cardClicked(cardID) })
    }
}
