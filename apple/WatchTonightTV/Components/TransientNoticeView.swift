import SwiftUI
import WatchTonightKit

/// Top-center glass capsule: icon + text + optional Retry (UI-SPEC §9). Glass is allowed here: floating chrome (D8).
struct TransientNoticeView: View {
    let notice: TVNoticeCenter.Notice
    let onRetry: (() -> Void)?
    let onDismiss: () -> Void
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        HStack(spacing: WTSpacing.lg) {
            Image(systemName: notice.systemImage)
                .foregroundStyle(WTColor.negative)
                .accessibilityHidden(true)
            Text(notice.text)
                .font(.callout)
                .lineLimit(2)
            if let onRetry {
                Button("Retry", action: onRetry)
                    .buttonStyle(.bordered)
                    .controlSize(.small)
            }
            Button(action: onDismiss) {
                Image(systemName: "xmark")
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .accessibilityLabel(Text("Dismiss"))
        }
        .padding(.horizontal, WTSpacing.xxl)
        .padding(.vertical, WTSpacing.lg)
        .background {
            if reduceTransparency {
                Capsule().fill(WTColor.muted)
            } else {
                Color.clear.wtGlass(.regular, in: Capsule())
            }
        }
        .frame(maxWidth: 1100)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(notice.text))
    }
}
