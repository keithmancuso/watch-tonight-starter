import SwiftUI
import WatchTonightKit

/// Service name on a brand-tinted fill with white text. Only for use inside dark artwork overlays
/// (ARCHITECTURE §3.10) — elsewhere use the Kit `ServiceLabel`.
struct ServicePill: View {
    let service: StreamingService
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        Text(service.displayName)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, WTSpacing.md)
            .padding(.vertical, WTSpacing.xs)
            .background(service.color.opacity(reduceTransparency ? 0.95 : 0.7), in: Capsule())
            .environment(\.colorScheme, .dark)
            .accessibilityLabel(Text(service.displayName))
    }
}

/// 10-ft "New" pill (Kit `NewEpisodesBadge` is sized for phones).
struct NewEpisodesPill: View {
    var body: some View {
        Text("New")
            .font(.caption2.weight(.bold))
            .padding(.horizontal, WTSpacing.md)
            .padding(.vertical, WTSpacing.xs)
            .background(WTColor.newBadge, in: Capsule())
            .foregroundStyle(WTColor.newBadgeText)
            .accessibilityLabel(Text("New episodes"))
    }
}
