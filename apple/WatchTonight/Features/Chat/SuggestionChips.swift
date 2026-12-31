import SwiftUI
import WatchTonightKit

/// Tappable prompt suggestions (UI-SPEC §7.2): brand-tinted capsules in one row when they fit, otherwise wrapped
/// with `FlowLayout` (always wrapped at accessibility text sizes).
/// SPEC-DEVIATION: the overflow fallback wraps instead of scrolling horizontally — a horizontal scroller is
/// invisible on Mac/iPad pointers and hid the last chip.
struct SuggestionChips: View {
    let items: [String]
    let onSelect: (String) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if typeSize >= .xxLarge {
            FlowLayout(spacing: WTSpacing.sm) { chips }
                .padding(.horizontal, WTSpacing.lg)
        } else {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: WTSpacing.sm) { chips }
                    .padding(.horizontal, WTSpacing.lg)
                FlowLayout(spacing: WTSpacing.sm) { chips }
                    .padding(.horizontal, WTSpacing.lg)
            }
        }
    }

    private var chips: some View {
        ForEach(items, id: \.self) { item in
            Button { onSelect(item) } label: {
                Text(item)
                    .font(.subheadline)
                    .foregroundStyle(WTColor.brand)
                    .padding(.horizontal, WTSpacing.md)
                    .padding(.vertical, WTSpacing.sm)
                    .frame(minHeight: 36)
                    .background(WTColor.brand.opacity(0.14), in: Capsule())
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Sends this question")
        }
    }
}
