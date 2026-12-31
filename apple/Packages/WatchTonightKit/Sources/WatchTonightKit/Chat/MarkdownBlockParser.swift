import Foundation

/// One renderable block (D17). Inline styling (bold, italic, code, links) survives inside each `AttributedString`.
public enum MarkdownBlock: Hashable, Sendable {
    case paragraph(AttributedString)
    case heading(level: Int, AttributedString)
    /// `ordinal` is nil for bullets; `depth` is 0 for a top-level list.
    case listItem(ordinal: Int?, depth: Int, AttributedString)
    case codeBlock(language: String?, String)
    case blockQuote([MarkdownBlock])
    /// Tables degrade to a pipe-delimited monospaced string.
    case table(rawText: String)
    case thematicBreak
}

/// Parses Markdown once with `AttributedString(markdown:options:)` (`.full`) and groups runs by `presentationIntent`.
/// Never throws: unparsable (partial, streaming) input falls back to a single paragraph of the raw text.
public enum MarkdownBlockParser {
    public static func blocks(from markdown: String) -> [MarkdownBlock] {
        let trimmed = markdown.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        var options = AttributedString.MarkdownParsingOptions()
        options.interpretedSyntax = .full
        options.failurePolicy = .returnPartiallyParsedIfPossible
        guard let attributed = try? AttributedString(markdown: trimmed, options: options) else {
            return [.paragraph(AttributedString(trimmed))]
        }
        let segments: [Segment] = attributed.runs[\.presentationIntent].compactMap { intent, range in
            let text = AttributedString(attributed[range])
            guard let intent else {
                return text.characters.isEmpty ? nil : Segment(components: [], text: text)
            }
            return Segment(components: intent.components, text: text)
        }
        let blocks = build(segments)
        return blocks.isEmpty ? [.paragraph(AttributedString(trimmed))] : blocks
    }

    struct Segment {
        /// Innermost first (Foundation order): e.g. `[paragraph, listItem, unorderedList]`.
        var components: [PresentationIntent.IntentType]
        var text: AttributedString
        var outermost: PresentationIntent.IntentType? { components.last }
    }

    // MARK: - Grouping

    static func build(_ segments: [Segment]) -> [MarkdownBlock] {
        var blocks: [MarkdownBlock] = []
        var index = 0
        while index < segments.count {
            let segment = segments[index]
            guard let outer = segment.outermost else {
                blocks.append(.paragraph(segment.text))
                index += 1
                continue
            }
            switch outer.kind {
            case .blockQuote:
                let group = take(segments, from: &index, while: { $0.outermost?.identity == outer.identity })
                blocks.append(.blockQuote(build(group.map { Segment(components: $0.components.dropLast(), text: $0.text) })))
            case .table:
                let group = take(segments, from: &index, while: { $0.outermost?.identity == outer.identity })
                blocks.append(.table(rawText: tableText(group)))
            case .orderedList, .unorderedList:
                let group = take(segments, from: &index, while: { $0.outermost?.identity == outer.identity })
                blocks.append(contentsOf: listBlocks(group))
            default:
                blocks.append(leaf(segment))
                index += 1
            }
        }
        return blocks
    }

    private static func take(_ segments: [Segment], from index: inout Int, while predicate: (Segment) -> Bool) -> [Segment] {
        var group: [Segment] = []
        while index < segments.count, predicate(segments[index]) {
            group.append(segments[index])
            index += 1
        }
        return group
    }

    /// Flattens a (possibly nested) list into `listItem` blocks with `depth`; non-paragraph children keep their own kind.
    private static func listBlocks(_ segments: [Segment]) -> [MarkdownBlock] {
        var blocks: [MarkdownBlock] = []
        var lastItemIdentity: Int?
        for segment in segments {
            let lists = segment.components.filter { if case .orderedList = $0.kind { true } else if case .unorderedList = $0.kind { true } else { false } }
            let depth = max(lists.count - 1, 0)
            guard let itemIndex = segment.components.firstIndex(where: { if case .listItem = $0.kind { true } else { false } }),
                  case .listItem(let ordinal) = segment.components[itemIndex].kind else {
                blocks.append(leaf(segment))
                continue
            }
            let item = segment.components[itemIndex]
            let parentIsOrdered: Bool = {
                guard itemIndex + 1 < segment.components.count, case .orderedList = segment.components[itemIndex + 1].kind else { return false }
                return true
            }()
            let inner = segment.components.first
            switch inner?.kind {
            case .paragraph, .header, nil:
                if lastItemIdentity == item.identity, case .listItem(let ord, let d, var text)? = blocks.last {
                    text.append(AttributedString("\n"))
                    text.append(segment.text)
                    blocks[blocks.count - 1] = .listItem(ordinal: ord, depth: d, text)
                } else {
                    blocks.append(.listItem(ordinal: parentIsOrdered ? ordinal : nil, depth: depth, segment.text))
                }
                lastItemIdentity = item.identity
            default:
                blocks.append(leaf(segment))
            }
        }
        return blocks
    }

    private static func leaf(_ segment: Segment) -> MarkdownBlock {
        switch segment.components.first?.kind {
        case .header(let level): .heading(level: level, segment.text)
        case .codeBlock(let language): .codeBlock(language: language?.isEmpty == true ? nil : language, codeText(segment.text))
        case .thematicBreak: .thematicBreak
        case .blockQuote: .blockQuote([.paragraph(segment.text)])
        default: .paragraph(segment.text)
        }
    }

    private static func codeText(_ text: AttributedString) -> String {
        var string = String(text.characters)
        while string.hasSuffix("\n") { string.removeLast() }
        return string
    }

    /// Reconstructs a pipe table: header, `---` separator, rows.
    private static func tableText(_ segments: [Segment]) -> String {
        var rows: [(key: Int, cells: [String])] = []
        var headerKey: Int?
        for segment in segments {
            guard let row = segment.components.first(where: { component in
                switch component.kind {
                case .tableHeaderRow, .tableRow: true
                default: false
                }
            }) else { continue }
            if case .tableHeaderRow = row.kind { headerKey = row.identity }
            let cell = String(segment.text.characters)
            if let last = rows.indices.last, rows[last].key == row.identity {
                rows[last].cells.append(cell)
            } else {
                rows.append((key: row.identity, cells: [cell]))
            }
        }
        var lines: [String] = []
        for row in rows {
            lines.append("| " + row.cells.joined(separator: " | ") + " |")
            if row.key == headerKey {
                lines.append("|" + row.cells.map { _ in "---" }.joined(separator: "|") + "|")
            }
        }
        return lines.joined(separator: "\n")
    }
}
