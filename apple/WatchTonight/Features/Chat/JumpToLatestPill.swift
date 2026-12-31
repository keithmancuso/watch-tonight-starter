import SwiftUI
import WatchTonightKit

/// Floating "Jump to latest" capsule shown when the transcript is scrolled away from the bottom while new
/// content arrives (UI-SPEC §7.2). Glass: floating chrome, never inside the scroll content (D8).
struct JumpToLatestPill: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label("Jump to latest", systemImage: "arrow.down")
                .font(.subheadline.weight(.medium))
                .padding(.horizontal, WTSpacing.xs)
                .padding(.vertical, WTSpacing.xxs)
        }
        .wtGlassButtonStyle()
        .buttonBorderShape(.capsule)
        .accessibilityHint("Scrolls to the newest message")
    }
}
