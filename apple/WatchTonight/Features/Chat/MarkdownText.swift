import SwiftUI
import WatchTonightKit

/// Renders Kit `MarkdownBlock`s (UI-SPEC §7.2). While streaming only the trailing block is re-parsed: the
/// text before the last blank line is parsed once and memoised.
struct MarkdownText: View {
    @State private var rendered: Rendered
    private let text: String
    private let isStreaming: Bool

    init(text: String, isStreaming: Bool = false) {
        self.text = text
        self.isStreaming = isStreaming
        _rendered = State(initialValue: Rendered(text: text, streaming: isStreaming))
    }

    init(blocks: [MarkdownBlock]) {
        text = ""
        isStreaming = false
        _rendered = State(initialValue: Rendered(fixed: blocks))
    }

    var body: some View {
        MarkdownBlocksView(blocks: rendered.blocks)
            .onChange(of: text) { _, newText in rendered.update(newText, streaming: isStreaming) }
            .onChange(of: isStreaming) { _, streaming in rendered.update(text, streaming: streaming) }
    }

    /// Memo of the stable prefix (everything before the last blank line) and its parsed blocks.
    struct Rendered {
        private(set) var blocks: [MarkdownBlock]
        private var prefix = ""
        private var prefixBlocks: [MarkdownBlock] = []
        private var fixed = false

        init(text: String, streaming: Bool) {
            blocks = []
            update(text, streaming: streaming)
        }

        init(fixed blocks: [MarkdownBlock]) {
            self.blocks = blocks
            fixed = true
        }

        mutating func update(_ text: String, streaming: Bool) {
            guard !fixed else { return }
            guard streaming, let split = Self.splitPoint(in: text) else {
                blocks = MarkdownBlockParser.blocks(from: text)
                prefix = ""
                prefixBlocks = []
                return
            }
            let head = String(text[..<split])
            if head != prefix {
                prefix = head
                prefixBlocks = MarkdownBlockParser.blocks(from: head)
            }
            blocks = prefixBlocks + MarkdownBlockParser.blocks(from: String(text[split...]))
        }

        /// Index of the last blank line, unless it would cut a fenced code block open.
        private static func splitPoint(in text: String) -> String.Index? {
            guard let range = text.range(of: "\n\n", options: .backwards) else { return nil }
            let head = text[..<range.lowerBound]
            let fences = head.components(separatedBy: "```").count - 1
            return fences.isMultiple(of: 2) ? range.upperBound : nil
        }
    }
}

/// Block list → views (paragraph, heading, list item, code, quote, table, rule).
struct MarkdownBlocksView: View {
    let blocks: [MarkdownBlock]

    var body: some View {
        VStack(alignment: .leading, spacing: WTSpacing.sm) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                MarkdownBlockView(block: block)
            }
        }
        .tint(WTColor.brand)
        .wtTextSelectable()
        .wtLinkPointer()
    }
}

struct MarkdownBlockView: View {
    let block: MarkdownBlock

    var body: some View {
        switch block {
        case .paragraph(let text):
            Text(text).font(.body)
        case .heading(let level, let text):
            Text(text)
                .font(level <= 2 ? .headline : .subheadline.bold())
                .padding(.top, WTSpacing.xs)
                .accessibilityAddTraits(.isHeader)
        case .listItem(let ordinal, let depth, let text):
            HStack(alignment: .firstTextBaseline, spacing: WTSpacing.xs) {
                Text(ordinal.map { "\($0)." } ?? "•")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .frame(minWidth: 16, alignment: .leading)
                    .accessibilityHidden(ordinal == nil)
                Text(text).font(.body)
            }
            .padding(.leading, CGFloat(depth) * 16)
        case .codeBlock(_, let code):
            ScrollView(.horizontal) {
                Text(code)
                    .font(.callout.monospaced())
                    .padding(WTSpacing.md)
            }
            .scrollIndicators(.hidden)
            .background(WTColor.muted, in: WTRadius.shape(8))
        case .blockQuote(let children):
            HStack(alignment: .top, spacing: WTSpacing.md) {
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(WTColor.brand)
                    .frame(width: 3)
                    .accessibilityHidden(true)
                MarkdownBlocksView(blocks: children)
            }
        case .table(let rawText):
            ScrollView(.horizontal) {
                Text(rawText)
                    .font(.callout.monospaced())
                    .padding(WTSpacing.md)
            }
            .scrollIndicators(.hidden)
            .background(WTColor.muted, in: WTRadius.shape(8))
        case .thematicBreak:
            Divider()
        }
    }
}
