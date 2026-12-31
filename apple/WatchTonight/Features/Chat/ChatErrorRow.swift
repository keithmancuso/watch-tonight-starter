import SwiftUI
import WatchTonightKit

/// Inline failure row under the last message (UI-SPEC §7.2): glyph + text + Retry. The user's message stays.
struct ChatErrorRow: View {
    let text: String
    let retry: () -> Void

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: WTSpacing.sm) {
            Image(systemName: "exclamationmark.triangle")
                .foregroundStyle(WTColor.negative)
                .accessibilityHidden(true)
            Text(text)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button("Retry", action: retry)
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
                .controlSize(.small)
                .tint(WTColor.brand)
        }
        .padding(WTSpacing.md)
        .background(WTRadius.shape(WTRadius.row).strokeBorder(WTColor.border))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Reply failed: \(text)"))
    }
}
