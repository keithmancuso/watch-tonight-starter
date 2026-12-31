import SwiftUI
import WatchTonightKit

/// Composer (UI-SPEC §7.2): multi-line field + solid brand send/stop button. `.floating` wraps it in glass for
/// `safeAreaBar`; `.inline` uses a card fill for placement inside scrolling content (D8: no glass there).
struct ChatInputBar: View {
    enum Style { case floating, inline }

    @Bindable var session: ChatSession
    let placeholder: String
    var style: Style = .floating
    /// Focus the field when the bar appears (iPad/Mac; never on iPhone).
    var autoFocus = false

    @Environment(NetworkMonitor.self) private var network
    @FocusState private var isFocused: Bool

    private var isOnline: Bool { network.isOnline }

    var body: some View {
        VStack(spacing: WTSpacing.xs) {
            field
            if !isOnline {
                Text("Chat needs a connection")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, style == .floating ? WTSpacing.lg : 0)
        .padding(.bottom, style == .floating ? WTSpacing.sm : 0)
        .onAppear { if autoFocus { isFocused = true } }
        .focusedValue(\.chatActions, ChatActions(
            send: send, stop: session.stop, clear: { Task { await session.clear() } },
            canSend: session.canSend, isBusy: session.isBusy
        ))
    }

    @ViewBuilder
    private var field: some View {
        let row = HStack(alignment: .bottom, spacing: WTSpacing.sm) {
            TextField(placeholder, text: $session.draft, axis: .vertical)
                .lineLimit(1...6)
                .textFieldStyle(.plain)
                .font(.body)
                .focused($isFocused)
                .disabled(!isOnline)
                .onKeyPress(.return, phases: .down, action: handleReturn)
                .onKeyPress(.escape) {
                    guard session.isBusy else { return .ignored }
                    session.stop()
                    return .handled
                }
                .accessibilityLabel("Message")
                .accessibilityHint(session.isBusy ? Text("Reply in progress") : Text("Return sends; Shift-Return adds a line"))
                .padding(.vertical, 6)
            SendButton(isBusy: session.isBusy, canSend: session.canSend && isOnline) {
                if session.isBusy { session.stop() } else { send() }
            }
        }
        .padding(.leading, 14)
        .padding(.trailing, WTSpacing.sm)
        .padding(.vertical, WTSpacing.sm)

        switch style {
        case .floating:
            row.wtGlass(.regular, in: WTRadius.shape(WTRadius.input))
                .overlay(WTRadius.shape(WTRadius.input).strokeBorder(WTColor.border))
        case .inline:
            row.background(WTColor.card, in: WTRadius.shape(WTRadius.input))
                .overlay(WTRadius.shape(WTRadius.input).strokeBorder(WTColor.border))
        }
    }

    private func send() {
        guard session.canSend, isOnline else { return }
        let text = session.draft
        Task { await session.send(text) }
    }

    private func handleReturn(_ press: KeyPress) -> KeyPress.Result {
        if press.modifiers.contains(.shift) || press.modifiers.contains(.option) { return .ignored }
        guard !session.isBusy else { return .handled }
        send()
        return .handled
    }
}

/// 32 pt solid `wt.brand` circle: `arrow.up` to send, `stop.fill` while a reply streams.
struct SendButton: View {
    let isBusy: Bool
    let canSend: Bool
    let action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isEnabled: Bool { isBusy || canSend }

    var body: some View {
        Button(action: action) {
            Image(systemName: isBusy ? "stop.fill" : "arrow.up")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 32, height: 32)
                .background(WTColor.brand, in: Circle())
                .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace))
                .opacity(isEnabled ? 1 : 0.45)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .accessibilityLabel(isBusy ? Text("Stop") : Text("Send"))
        .accessibilityHint(isBusy ? Text("Keeps the partial reply") : Text(""))
    }
}
