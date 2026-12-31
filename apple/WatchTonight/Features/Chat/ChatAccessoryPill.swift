import SwiftUI
import WatchTonightKit

/// iPhone tab-bar accessory (UI-SPEC §7.1), placed by `PlatformTabViewChrome` inside `tabViewBottomAccessory`
/// (which supplies the glass). Expanded: glyph · state text · arrow; inline (`isInline`): glyph + "Ask".
struct ChatAccessoryPill: View {
    let session: ChatSession
    var isInline = false
    let action: () -> Void

    init(session: ChatSession, isInline: Bool = false, action: @escaping () -> Void) {
        self.session = session
        self.isInline = isInline
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: AppTab.chat.systemImage)
                    .foregroundStyle(WTColor.brand)
                    .font(.body.weight(.medium))
                if isInline {
                    Text("Ask")
                        .font(.subheadline.weight(.medium))
                } else {
                    status
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 14)
            .frame(maxWidth: isInline ? nil : .infinity, minHeight: isInline ? 0 : 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Chat with your watchlist")
        .accessibilityValue(Text(accessibilityState))
        .accessibilityHint("Opens the chat")
    }

    @ViewBuilder
    private var status: some View {
        if session.isBusy {
            ShimmerText("Replying…")
                .font(.subheadline)
        } else if session.hasUnreadReply, let preview {
            HStack(spacing: WTSpacing.sm) {
                Circle()
                    .fill(WTColor.brand)
                    .frame(width: 8, height: 8)
                    .accessibilityHidden(true)
                Text(preview)
                    .font(.subheadline)
                    .lineLimit(1)
            }
        } else {
            Text("Ask about your shows…")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    /// First line of the newest assistant reply.
    private var preview: String? {
        guard let reply = session.messages.last(where: { $0.role == .assistant })?.plainText else { return nil }
        let line = reply.split(whereSeparator: \.isNewline).first.map(String.init) ?? reply
        return line.isEmpty ? nil : line
    }

    private var accessibilityState: String {
        if session.isBusy { return "Replying" }
        if session.hasUnreadReply, let preview { return "New reply: \(preview)" }
        return "Idle"
    }
}
