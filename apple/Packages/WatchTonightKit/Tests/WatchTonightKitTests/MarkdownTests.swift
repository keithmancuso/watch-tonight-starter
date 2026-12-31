import Foundation
import Testing
@testable import WatchTonightKit

@Suite("MarkdownBlockParser")
struct MarkdownTests {
    private func plain(_ text: AttributedString) -> String { String(text.characters) }

    @Test func agentReplyFixture() throws {
        let markdown = String(decoding: try Fixtures.data("markdown-agent-reply.md"), as: UTF8.self)
        let blocks = MarkdownBlockParser.blocks(from: markdown)
        guard case .heading(let level, let title) = blocks[0] else { Issue.record("expected heading, got \(blocks[0])"); return }
        #expect(level == 2 && plain(title) == "Tonight's picks")
        guard case .paragraph(let intro) = blocks[1] else { Issue.record("expected paragraph"); return }
        #expect(plain(intro) == "Based on your list, here are three good options:")
        #expect(intro.runs.contains { $0.inlinePresentationIntent?.contains(.stronglyEmphasized) == true })

        guard case .listItem(let ordinal1, let depth1, let item1) = blocks[2] else { Issue.record("expected list item"); return }
        #expect(ordinal1 == 1 && depth1 == 0 && plain(item1).hasPrefix("Severance (Apple TV+)"))
        guard case .listItem(let ordinal3, _, let item3) = blocks[4] else { Issue.record("expected list item"); return }
        #expect(ordinal3 == 3)
        #expect(item3.runs.contains { $0.link != nil })                                       // link survives inside the block

        guard case .blockQuote(let quoted) = blocks[5], case .paragraph(let quote) = quoted.first else { Issue.record("expected blockquote"); return }
        #expect(plain(quote).hasPrefix("Riley has Sugar queued alone"))
        #expect(quote.runs.contains { $0.inlinePresentationIntent?.contains(.stronglyEmphasized) == true })

        guard case .paragraph(let lead) = blocks[6] else { Issue.record("expected paragraph"); return }
        #expect(plain(lead) == "Shows with new episodes:")
        let bullets = blocks[7...10].map { block -> (Int?, Int, String)? in
            if case .listItem(let o, let d, let t) = block { return (o, d, plain(t)) } else { return nil }
        }
        #expect(bullets[0]?.0 == nil && bullets[0]?.1 == 0 && bullets[0]?.2 == "Beef")
        #expect(bullets[1]?.2 == "Deli Boys")
        #expect(bullets[2]?.1 == 1 && bullets[2]?.2 == "Deli Boys S1 E7 aired Friday")         // nested depth
        #expect(bullets[3]?.2 == "The Mentalist")

        guard case .table(let raw) = blocks[11] else { Issue.record("expected table, got \(blocks[11])"); return }
        #expect(raw == "| Show | Service | Progress |\n|---|---|---|\n| Severance | Apple TV+ | S2 E4 |\n| Beef | Netflix | S2 E2 |")
        guard case .codeBlock(let language, let code) = blocks[12] else { Issue.record("expected code block"); return }
        #expect(language == "json" && code == "{\"status\": \"watching\"}")
        #expect(blocks[13] == .thematicBreak)
        guard case .paragraph(let tail) = blocks[14] else { Issue.record("expected paragraph"); return }
        #expect(plain(tail) == "Want me to mark any of these as up next?")
        #expect(blocks.count == 15)
    }

    @Test func headingsAndInlineStyles() {
        let blocks = MarkdownBlockParser.blocks(from: "# One\n\n### Three\n\nSome *italic* and `code` text.")
        #expect(blocks.count == 3)
        guard case .heading(1, _) = blocks[0], case .heading(3, _) = blocks[1], case .paragraph(let para) = blocks[2] else {
            Issue.record("unexpected blocks \(blocks)"); return
        }
        #expect(para.runs.contains { $0.inlinePresentationIntent?.contains(.emphasized) == true })
        #expect(para.runs.contains { $0.inlinePresentationIntent?.contains(.code) == true })
    }

    @Test func multiParagraphListItemsMerge() {
        let blocks = MarkdownBlockParser.blocks(from: "1. First item\n\n   Continued paragraph.\n2. Second")
        #expect(blocks.count == 2)
        guard case .listItem(1, 0, let first) = blocks[0], case .listItem(2, 0, let second) = blocks[1] else { Issue.record("\(blocks)"); return }
        #expect(plain(first) == "First item\nContinued paragraph.")
        #expect(plain(second) == "Second")
    }

    @Test func codeBlockWithoutLanguageAndIndentedCode() {
        let blocks = MarkdownBlockParser.blocks(from: "```\nplain\ncode\n```")
        #expect(blocks == [.codeBlock(language: nil, "plain\ncode")])
    }

    @Test func partialStreamingInputNeverThrowsOrEmpties() {
        let partials = [
            "Here is a list:\n\n- item one\n- **bold unfinished",
            "```js\nlet x =",
            "| a | b |\n|---|",
            "> quote without end\n> ",
            "[link](https://",
            "**",
            "1.",
            "#",
        ]
        for partial in partials {
            let blocks = MarkdownBlockParser.blocks(from: partial)
            #expect(!blocks.isEmpty, "\(partial.debugDescription) produced no blocks")
        }
        #expect(MarkdownBlockParser.blocks(from: "").isEmpty)
        #expect(MarkdownBlockParser.blocks(from: "   \n\n").isEmpty)
        let single = MarkdownBlockParser.blocks(from: "plain text")
        #expect(single.count == 1)
        if case .paragraph(let text) = single[0] { #expect(plain(text) == "plain text") } else { Issue.record("expected paragraph") }
    }
}
