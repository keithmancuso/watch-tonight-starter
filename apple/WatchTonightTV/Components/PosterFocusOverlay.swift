import SwiftUI
import WatchTonightKit

/// Bottom gradient shown on a focused poster: service pill · progress (UI-SPEC §9).
/// Decorative — the card Button carries the accessibility label/value.
struct PosterFocusOverlay: View {
    let show: Show
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    private var meta: String? { show.cardCaption }

    var body: some View {
        HStack(spacing: WTSpacing.sm) {
            ServicePill(service: show.streamingService)
            if let meta {
                Text(meta)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.9))
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(WTSpacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .shadow(color: .black.opacity(0.6), radius: 4, y: 1)
        .environment(\.colorScheme, .dark)
        .accessibilityHidden(true)
    }

    /// Darkening scrim behind the overlay text; applied over the whole artwork so the text always has contrast.
    static func scrim(reduceTransparency: Bool) -> AnyShapeStyle {
        if reduceTransparency { return AnyShapeStyle(Color.black.opacity(0.75)) }
        return AnyShapeStyle(LinearGradient(
            stops: [.init(color: .black.opacity(0.25), location: 0), .init(color: .black.opacity(0.5), location: 0.5),
                    .init(color: .black.opacity(0.9), location: 1)],
            startPoint: .top, endPoint: .bottom))
    }
}
