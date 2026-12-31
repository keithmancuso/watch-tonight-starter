import SwiftUI
import WatchTonightKit

/// One tool call in an assistant message (UI-SPEC §7.2): collapsed hairline row with a state capsule; expanded
/// shows parameters and result/error as pretty JSON.
struct ToolCallRow: View {
    let tool: ToolInvocation
    @State private var isExpanded = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let jsonCap = 6000

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(WTMotion.resolved(WTMotion.layout, reduceMotion: reduceMotion)) { isExpanded.toggle() }
            } label: {
                HStack(spacing: WTSpacing.sm) {
                    Image(systemName: "wrench.and.screwdriver")
                        .foregroundStyle(.secondary)
                    Text(ToolDisplay.name(for: tool.toolName))
                        .font(.subheadline)
                        .lineLimit(1)
                    Spacer(minLength: WTSpacing.sm)
                    ToolStateCapsule(state: tool.state)
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tertiary)
                        .rotationEffect(.degrees(isExpanded ? 90 : 0))
                }
                .padding(.horizontal, WTSpacing.md)
                .padding(.vertical, 10)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(ToolDisplay.accessibilityLabel(tool)))
            .accessibilityHint(isExpanded ? Text("Collapses details") : Text("Expands parameters and result"))
            .accessibilityAction(named: isExpanded ? Text("Collapse") : Text("Expand")) { isExpanded.toggle() }

            if isExpanded {
                Divider()
                VStack(alignment: .leading, spacing: WTSpacing.sm) {
                    eyebrow("Parameters")
                    json(tool.input?.prettyPrinted ?? (tool.inputText.isEmpty ? "—" : tool.inputText))
                    if tool.output != nil || tool.errorText != nil {
                        eyebrow("Result")
                        if let errorText = tool.errorText {
                            Text(errorText).font(.caption).foregroundStyle(WTColor.negative)
                        } else if let output = tool.output {
                            json(output.prettyPrinted)
                        }
                    }
                }
                .padding(WTSpacing.md)
            }
        }
        .background(WTRadius.shape(10).strokeBorder(WTColor.border))
        .clipShape(WTRadius.shape(10))
    }

    private func eyebrow(_ title: LocalizedStringKey) -> some View {
        Text(title)
            .font(WTFont.eyebrow)
            .textCase(.uppercase)
            .tracking(WTFont.eyebrowTracking)
            .foregroundStyle(.secondary)
    }

    private func json(_ text: String) -> some View {
        ScrollView(.horizontal) {
            Text(text.count > Self.jsonCap ? String(text.prefix(Self.jsonCap)) + "…" : text)
                .font(.caption.monospaced())
                .padding(WTSpacing.sm)
        }
        .scrollIndicators(.hidden)
        .background(WTColor.muted, in: WTRadius.shape(6))
        .wtTextSelectable()
    }
}

/// Pending / Running / Completed / Error capsule (`ToolDisplay.stateLabel/stateSymbol`).
struct ToolStateCapsule: View {
    let state: ToolInvocation.State
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Label(ToolDisplay.stateLabel(state), systemImage: ToolDisplay.stateSymbol(state))
            .font(.caption2.weight(.medium))
            .symbolEffect(.pulse, isActive: isRunning && !reduceMotion)
            .foregroundStyle(color)
            .padding(.horizontal, WTSpacing.sm)
            .padding(.vertical, 3)
            .background(WTColor.muted, in: Capsule())
            .accessibilityHidden(true)
    }

    private var isRunning: Bool { state == .inputAvailable || state == .approvalRequested }

    private var color: Color {
        switch state {
        case .outputAvailable: WTColor.positive
        case .outputError, .outputDenied: WTColor.negative
        case .inputStreaming, .inputAvailable, .approvalRequested: .secondary
        }
    }
}
