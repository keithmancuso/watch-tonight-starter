import SwiftUI
import WatchTonightKit

/// Empty transcript (UI-SPEC §7.2): glyph, `ChatTarget.emptyTitle/emptySubtitle`, and suggestion chips that send.
struct ChatEmptyState: View {
    let target: ChatTarget
    let onSuggestion: (String) -> Void

    var body: some View {
        VStack(spacing: WTSpacing.lg) {
            Image(systemName: target.isShow ? "tv" : "bubble.left.and.bubble.right")
                .font(.title)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            VStack(spacing: WTSpacing.xs) {
                Text(target.emptyTitle)
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                Text(target.emptySubtitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, WTSpacing.lg)
            SuggestionChips(items: target.suggestions, onSelect: onSuggestion)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, WTSpacing.xxl)
    }
}
