import Foundation
import SwiftUI

/// OKLCH → sRGB converter (same math as `Scripts/gen_colors.py`; `OKLCHTests` pin both against the web palette).
public struct OKLCH: Hashable, Sendable {
    public var l: Double
    public var c: Double
    public var h: Double      // degrees
    public var alpha: Double

    public init(l: Double, c: Double, h: Double, alpha: Double = 1) {
        self.l = l
        self.c = c
        self.h = h
        self.alpha = alpha
    }

    /// Parses `oklch(0.637 0.237 25.331)` and `oklch(1 0 0 / 10%)`.
    public init?(css: String) {
        let trimmed = css.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.lowercased().hasPrefix("oklch("), trimmed.hasSuffix(")") else { return nil }
        let inner = trimmed.dropFirst(6).dropLast()
        let slash = inner.split(separator: "/", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
        let parts = slash[0].split(separator: " ").map(String.init)
        guard parts.count == 3, let l = Double(parts[0]), let c = Double(parts[1]) else { return nil }
        let hue = parts[2] == "none" ? 0 : Double(parts[2])
        guard let h = hue else { return nil }
        var alpha = 1.0
        if slash.count == 2 {
            let raw = slash[1]
            if raw.hasSuffix("%"), let pct = Double(raw.dropLast()) { alpha = pct / 100 }
            else if let value = Double(raw) { alpha = value }
            else { return nil }
        }
        self.init(l: l, c: c, h: h, alpha: alpha)
    }

    /// Gamma-encoded sRGB components clamped to 0...1.
    public var srgb: (r: Double, g: Double, b: Double) {
        let hr = h * .pi / 180
        let a = c * cos(hr)
        let b = c * sin(hr)
        // OKLab → LMS (cube roots)
        let l_ = l + 0.3963377774 * a + 0.2158037573 * b
        let m_ = l - 0.1055613458 * a - 0.0638541728 * b
        let s_ = l - 0.0894841775 * a - 1.2914855480 * b
        let L = l_ * l_ * l_
        let M = m_ * m_ * m_
        let S = s_ * s_ * s_
        // LMS → linear sRGB
        let rl = +4.0767416621 * L - 3.3077115913 * M + 0.2309699292 * S
        let gl = -1.2684380046 * L + 2.6097574011 * M - 0.3413193965 * S
        let bl = -0.0041960863 * L - 0.7034186147 * M + 1.7076147010 * S
        return (Self.gamma(rl), Self.gamma(gl), Self.gamma(bl))
    }

    /// "#RRGGBB" (alpha ignored).
    public var hexString: String {
        let (r, g, b) = srgb
        func channel(_ v: Double) -> Int { Int((v * 255).rounded()) }
        return String(format: "#%02X%02X%02X", channel(r), channel(g), channel(b))
    }

    public var color: Color {
        let (r, g, b) = srgb
        return Color(.sRGB, red: r, green: g, blue: b, opacity: alpha)
    }

    private static func gamma(_ linear: Double) -> Double {
        let v = min(max(linear, 0), 1)
        return v <= 0.0031308 ? 12.92 * v : 1.055 * pow(v, 1 / 2.4) - 0.055
    }
}
