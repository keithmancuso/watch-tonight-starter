import SwiftUI
import WatchTonightKit

/// One transcript entry (UI-SPEC §7.2). User → trailing muted bubble; assistant → leading, a brand `sparkles`
/// mark beside the body: tool rows, Markdown text, sources. An empty assistant message that is still active shows
/// a shimmer.
struct ChatMessageView: View {
    let message: UIMessage
    let target: ChatTarget
    /// True for the assistant message currently being streamed.
    var isActive = false
    /// Shows the persisted error marker of an older failed reply.
    var showsErrorMarker = false

    var body: some View {
        switch message.role {
        case .user:
            userBubble
        case .assistant, .system:
            assistantBody
        }
    }

    // MARK: - User

    private var userBubble: some View {
        HStack {
            Spacer(minLength: 48)
            Text(message.plainText)
                .font(.body)
                .padding(.vertical, 10)
                .padding(.horizontal, 14)
                .background(WTColor.muted, in: WTRadius.shape(WTRadius.bubble))
                .overlay(WTRadius.shape(WTRadius.bubble).strokeBorder(WTColor.border))
                .frame(maxWidth: 560, alignment: .trailing)
                .wtTextSelectable()
                .contextMenu {
                    Button("Copy", systemImage: "doc.on.doc") { ChatClipboard.copy(message.plainText) }
                }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("You said: \(message.plainText)"))
    }

    // MARK: - Assistant

    private var text: String { message.plainText }
    private var tools: [ToolInvocation] { message.toolParts }
    private var sources: [ChatSource] { ChatSource.sources(of: message) }

    private var assistantBody: some View {
        HStack(alignment: .top, spacing: WTSpacing.md) {
            AssistantMark()
            assistantContent
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Assistant")
    }

    private var assistantContent: some View {
        VStack(alignment: .leading, spacing: WTSpacing.sm) {
            ForEach(tools, id: \.toolCallId) { tool in
                if tool.isWebSearch, target.isShow {
                    WebSearchRow(tool: tool)
                } else {
                    ToolCallRow(tool: tool)
                }
            }
            if text.isEmpty, isActive, tools.allSatisfy(\.isComplete) {
                ShimmerText(target.isShow ? "Searching…" : "Thinking…")
            } else if !text.isEmpty {
                MarkdownText(text: text, isStreaming: isActive)
                    .contextMenu {
                        Button("Copy", systemImage: "doc.on.doc") { ChatClipboard.copy(text) }
                    }
            }
            if !sources.isEmpty {
                SourcesDisclosure(sources: sources)
            }
            if showsErrorMarker, let errorText = message.errorText {
                Label(errorText, systemImage: "exclamationmark.triangle")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 2)   // aligns the first text line with the mark
    }
}

/// 26 pt brand-tinted `sparkles` disc that opens every assistant turn.
struct AssistantMark: View {
    var body: some View {
        Image(systemName: "sparkles")
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(WTColor.brand)
            .frame(width: 26, height: 26)
            .background(WTColor.brand.opacity(0.14), in: Circle())
            .accessibilityHidden(true)
    }
}
