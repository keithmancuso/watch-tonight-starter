import Foundation
import Testing
@testable import WatchTonightKit

@Suite("OKLCH")
struct OKLCHTests {
    private func hex(_ css: String) throws -> String {
        try #require(OKLCH(css: css)).hexString
    }

    @Test func neutralPins() throws {
        #expect(try hex("oklch(0.145 0 0)") == "#0A0A0A")   // dark background
        #expect(try hex("oklch(0.205 0 0)") == "#171717")   // dark card
        #expect(try hex("oklch(0.269 0 0)") == "#262626")   // dark muted
        #expect(try hex("oklch(0.708 0 0)") == "#A1A1A1")   // muted foreground
        #expect(try hex("oklch(0.985 0 0)") == "#FAFAFA")
        #expect(try hex("oklch(1 0 0)") == "#FFFFFF")
        #expect(try hex("oklch(0.97 0 0)") == "#F5F5F5")
    }

    @Test func netflixRedWithinTolerance() throws {
        let rgb = try #require(OKLCH(css: "oklch(0.637 0.237 25.331)")).srgb
        let expected = (0xFB, 0x2C, 0x36)
        #expect(abs(Int((rgb.r * 255).rounded()) - expected.0) <= 3)
        #expect(abs(Int((rgb.g * 255).rounded()) - expected.1) <= 3)
        #expect(abs(Int((rgb.b * 255).rounded()) - expected.2) <= 3)
    }

    @Test func servicePalettePins() throws {
        #expect(try hex("oklch(0.623 0.214 259.815)") == "#2B7FFF")   // max / disney
        #expect(try hex("oklch(0.852 0.199 91.936)") == "#FDC700")    // peacock
        #expect(try hex("oklch(0.707 0.165 254.624)") == "#51A2FF")   // paramount
        #expect(try hex("oklch(0.869 0 0)") == "#D4D4D4")             // appletv
        #expect(try hex("oklch(0.789 0.154 211.53)") == "#00D3F2")    // prime
        #expect(try hex("oklch(0.75 0.18 145)") == "#57CB60")         // recommendations
    }

    @Test func cssParsing() throws {
        let border = try #require(OKLCH(css: "oklch(1 0 0 / 10%)"))
        #expect(border.alpha == 0.1 && border.hexString == "#FFFFFF")
        let ratio = try #require(OKLCH(css: " oklch(0.5 0.1 none / 0.5) "))
        #expect(ratio.h == 0 && ratio.alpha == 0.5)
        #expect(OKLCH(css: "rgb(1 2 3)") == nil)
        #expect(OKLCH(css: "oklch(0.5 0.1)") == nil)
    }

    @Test func generatedCatalogMatchesConverter() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "Sources/WatchTonightKit/Resources/Colors.xcassets")
        let names = ["background", "card", "muted", "border", "brand", "star", "newBadge", "newBadgeText", "positive", "negative", "info"]
            + StreamingService.known.map { "service.\($0.rawID)" }
        for name in names {
            let file = root.appending(path: "wt.\(name).colorset/Contents.json")
            #expect(FileManager.default.fileExists(atPath: file.path()), "missing colorset \(name)")
        }
        let data = try Data(contentsOf: root.appending(path: "wt.service.netflix.colorset/Contents.json"))
        let json = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let colors = try #require(json["colors"] as? [[String: Any]])
        let dark = try #require(colors.first { ($0["appearances"] as? [[String: String]])?.first?["value"] == "dark" })
        let components = try #require((dark["color"] as? [String: Any])?["components"] as? [String: String])
        #expect(components["red"] == "0xFB" && components["green"] == "0x2C" && components["blue"] == "0x36")
    }
}
