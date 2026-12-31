import Foundation

/// Lenient http(s) URL parsing shared by artwork and deep-link code.
///
/// Never rewrites the input: Flixster thumbnails contain a second `https://` inside the path and
/// percent-encoding them yields HTTP 400, while `URL(string:)` on OS 26 accepts the raw string (D15).
public enum URLParsing {
    public static func httpURL(from raw: String) -> URL? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let url = URL(string: trimmed) else { return nil }
        guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else { return nil }
        guard let host = url.host(), !host.isEmpty else { return nil }
        return url
    }
}
