import SwiftUI
import WatchTonightKit

/// Scrolling transcript (UI-SPEC §7.2): anchored to the bottom, follows the stream while the reader is near the
/// end, otherwise offers `JumpToLatestPill`.
struct ChatThreadView: View {
    let session: ChatSession
    var maxWidth: CGFloat = 760

    @State private var position = ScrollPosition(edge: .bottom)
    @State private var isNearBottom = true
    @State private var hasUnseenContent = false
    @State private var containerHeight: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let bottomThreshold: CGFloat = 80

    /// Centres the empty state in the viewport; nil once there are messages.
    private var emptyStateHeight: CGFloat? {
        session.messages.isEmpty ? max(containerHeight - 2 * WTSpacing.lg, 0) : nil
    }

    var body: some View {
        ScrollView {
            ChatTranscriptView(session: session)
                .frame(maxWidth: maxWidth)
                .frame(maxWidth: .infinity, minHeight: emptyStateHeight)
                .padding(.horizontal, WTSpacing.lg)
                .padding(.vertical, WTSpacing.lg)
        }
        .scrollPosition($position)
        .defaultScrollAnchor(.bottom)
        .wtDismissesKeyboardInteractively()
        .wtSoftEdge(.bottom)
        .onScrollGeometryChange(for: CGFloat.self) { geometry in
            geometry.containerSize.height
        } action: { _, height in
            containerHeight = height
        }
        .onScrollGeometryChange(for: Bool.self) { geometry in
            geometry.contentOffset.y + geometry.containerSize.height >= geometry.contentSize.height - Self.bottomThreshold
        } action: { _, nearBottom in
            isNearBottom = nearBottom
            if nearBottom { hasUnseenContent = false }
        }
        .onChange(of: session.messages) { _, _ in
            if isNearBottom {
                position.scrollTo(edge: .bottom)
            } else {
                hasUnseenContent = true
            }
        }
        .overlay(alignment: .bottom) {
            if hasUnseenContent, !isNearBottom {
                JumpToLatestPill {
                    withAnimation(WTMotion.resolved(WTMotion.fade, reduceMotion: reduceMotion)) {
                        position.scrollTo(edge: .bottom)
                    }
                }
                .padding(.bottom, WTSpacing.md)
                .transition(.opacity)
            }
        }
        .animation(WTMotion.resolved(WTMotion.fade, reduceMotion: reduceMotion), value: hasUnseenContent)
    }
}
