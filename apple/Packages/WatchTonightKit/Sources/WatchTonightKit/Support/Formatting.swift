import Foundation

/// Small formatting helpers (counts, durations, byte sizes) so views never hand-roll these.
public enum Formatting {
    public static func count(_ value: Int, locale: Locale = .current) -> String {
        value.formatted(.number.locale(locale))
    }

    /// "184 ms" / "1.2 s"
    public static func milliseconds(_ ms: Int) -> String {
        if ms < 1000 { return "\(ms) ms" }
        let seconds = Double(ms) / 1000
        return "\(seconds.formatted(.number.precision(.fractionLength(1)))) s"
    }

    /// "12.3 MB"
    public static func bytes(_ count: Int) -> String {
        ByteCountFormatStyle(style: .file).format(Int64(count))
    }

    /// "423 shows" / "1 show"
    public static func showCount(_ count: Int) -> String {
        count == 1 ? "1 show" : "\(Formatting.count(count)) shows"
    }

    /// Percent-encodes a title for use inside a URL query value.
    public static func queryEncoded(_ text: String) -> String {
        text.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? text
    }
}
