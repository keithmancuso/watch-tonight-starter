import SwiftUI
import WatchTonightKit

/// Press feedback for show cards: scale 0.97 + brightness −0.05 with `WTMotion.press` (UI-SPEC §4).
struct CardButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .brightness(configuration.isPressed ? -0.05 : 0)
            .animation(WTMotion.resolved(WTMotion.press, reduceMotion: reduceMotion), value: configuration.isPressed)
    }
}
