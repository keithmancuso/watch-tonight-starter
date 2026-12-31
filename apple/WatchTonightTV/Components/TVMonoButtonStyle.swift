import SwiftUI
import WatchTonightKit

/// Apple TV app-style capsule for the detail card's action rows (UI-SPEC §9): unfocused = translucent dark grey
/// fill, white text, hairline grey border; focused = white fill, black text, scale 1.05. Also applied to `Menu`s.
struct TVMonoButtonStyle: ButtonStyle {
    /// Circular (uniform padding, `Circle` shape) for icon-only buttons such as the star.
    var circular = false

    func makeBody(configuration: Configuration) -> some View {
        FocusBody(configuration: configuration, circular: circular)
    }

    private struct FocusBody: View {
        let configuration: Configuration
        let circular: Bool
        @Environment(\.isFocused) private var isFocused
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

        var body: some View {
            configuration.label
                .font(.body.weight(.semibold))
                .foregroundStyle(isFocused ? Color.black : Color.white)
                .padding(.horizontal, circular ? WTSpacing.md : WTSpacing.xxl)
                .padding(.vertical, circular ? WTSpacing.md : WTSpacing.lg)
                .background(isFocused ? Color.white : Color(white: 0.12).opacity(reduceTransparency ? 1 : 0.7), in: shape)
                .overlay { shape.strokeBorder(Color.white.opacity(isFocused ? 0 : 0.22), lineWidth: 1) }
                .scaleEffect(configuration.isPressed ? 0.97 : (isFocused ? 1.05 : 1))
                .shadow(color: .black.opacity(isFocused && !reduceTransparency ? 0.35 : 0), radius: 16, y: 8)
                .animation(TVMotion.resolved(isFocused ? TVMotion.focusIn : TVMotion.focusOut, reduceMotion: reduceMotion),
                           value: isFocused)
                .animation(TVMotion.resolved(TVMotion.focusOut, reduceMotion: reduceMotion), value: configuration.isPressed)
        }

        private var shape: AnyInsettableShape { circular ? AnyInsettableShape(Circle()) : AnyInsettableShape(Capsule()) }
    }
}

/// Type-erased insettable shape (Capsule / Circle) for the mono style's fill and border.
nonisolated struct AnyInsettableShape: InsettableShape {
    private let pathBuilder: @Sendable (CGRect) -> Path
    private let insetBuilder: @Sendable (CGFloat) -> AnyInsettableShape

    init<S: InsettableShape>(_ shape: S) {
        pathBuilder = { shape.path(in: $0) }
        insetBuilder = { AnyInsettableShape(shape.inset(by: $0)) }
    }

    func path(in rect: CGRect) -> Path { pathBuilder(rect) }
    func inset(by amount: CGFloat) -> AnyInsettableShape { insetBuilder(amount) }
}
