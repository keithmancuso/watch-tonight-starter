import SwiftUI
import WatchTonightKit

/// System-like focused pill for plain-button rows : focused fill `white.opacity(0.92)`,
/// text flips to black, shadow, scale 1.03. `makeBody` returns a nested view that reads `isFocused`.
struct WTFocusStyle: ButtonStyle {
    var scale: CGFloat = 1.03
    var cornerRadius: CGFloat = TVLayout.doneRowRadius

    func makeBody(configuration: Configuration) -> some View {
        FocusBody(configuration: configuration, scale: scale, cornerRadius: cornerRadius)
    }

    private struct FocusBody: View {
        let configuration: Configuration
        let scale: CGFloat
        let cornerRadius: CGFloat
        @Environment(\.isFocused) private var isFocused
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
        @Environment(\.colorSchemeContrast) private var contrast
        /// The TV's own appearance. Unfocused rows follow it; only the focused (white) state forces light.
        @Environment(\.colorScheme) private var systemScheme

        var body: some View {
            configuration.label
                .foregroundStyle(isFocused ? Color.black : Color.primary)
                // Unfocused labels used to be forced to dark, which drew white text on the light card when the
                // Apple TV is set to Light appearance (2026-11-15). Follow the system scheme instead.
                .environment(\.colorScheme, isFocused ? .light : systemScheme)
                .background(fill, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                .overlay {
                    if contrast == .increased, !isFocused {
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.25), lineWidth: 1)
                    }
                }
                .scaleEffect(isFocused && !configuration.isPressed ? scale : 1)
                .shadow(color: .black.opacity(isFocused && !reduceTransparency ? 0.35 : 0), radius: 20, y: 10)
                .animation(TVMotion.resolved(isFocused ? TVMotion.focusIn : TVMotion.focusOut, reduceMotion: reduceMotion),
                           value: isFocused)
        }

        private var fill: Color {
            isFocused ? Color.white.opacity(0.92) : WTColor.card
        }
    }
}
