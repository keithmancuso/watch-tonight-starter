import SwiftUI
import WatchTonightKit

/// Bottom glass capsule above the tab bar/accessory: icon + text + optional action (UI-SPEC §4).
/// Rendered by `RootTabView` as a safe-area bar; the `NoticeCenter` decides what is shown and for how long.
struct TransientNotice: View {
    let notice: NoticeCenter.Notice
    let dismiss: @MainActor () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: WTSpacing.sm) {
            Image(systemName: notice.systemImage)
                .foregroundStyle(notice.tone == .failure ? AnyShapeStyle(WTColor.negative) : AnyShapeStyle(.secondary))
                .accessibilityHidden(true)
            Text(notice.text)
                .font(.subheadline)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
            if let title = notice.actionTitle, let action = notice.action {
                Button(title) {
                    action()
                    dismiss()
                }
                .font(.subheadline.weight(.semibold))
                .buttonStyle(.borderless)
                .tint(WTColor.brand)
            }
            Button("Dismiss", systemImage: "xmark") { dismiss() }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .accessibilityLabel(Text("Dismiss notice"))
        }
        .padding(.horizontal, WTSpacing.lg)
        .padding(.vertical, WTSpacing.md)
        .frame(minHeight: 44)
        .wtGlass(.regular, in: Capsule())
        .padding(.horizontal, WTSpacing.lg)
        .padding(.bottom, WTSpacing.sm)
        .frame(maxWidth: 560)
        .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(notice.text))
    }
}

/// Hosts the current notice of a `NoticeCenter` below `content` (animated; latest wins).
struct TransientNoticeHost: ViewModifier {
    let center: NoticeCenter
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver

    func body(content: Content) -> some View {
        content
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if let notice = center.current {
                    TransientNotice(notice: notice) { center.dismiss(notice.id) }
                        .id(notice.id)
                }
            }
            .animation(WTMotion.resolved(WTMotion.layout, reduceMotion: reduceMotion), value: center.current?.id)
            .onChange(of: voiceOver, initial: true) { _, running in center.voiceOverRunning = running }
    }
}
