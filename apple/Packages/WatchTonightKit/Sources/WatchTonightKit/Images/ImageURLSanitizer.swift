import Foundation

/// Artwork URL gate. Trims, rejects empty/non-http(s)/host-less strings, and **never rewrites** the input.
///
/// Verified 2026-09-01 against a live Flixster fixture (`shows-live-sample.json`, "Rooster"):
/// `URL(string:)` accepts the raw double-`https://` string and `absoluteString` round-trips byte-for-byte;
/// `curl -sI` on the raw URL → HTTP 200, while percent-encoding the inner `https://` (either fully or just
/// the slashes) → HTTP 400. So the raw string is the only form the server accepts (D15).
public enum ImageURLSanitizer {
    public static func url(from raw: String) -> URL? {
        URLParsing.httpURL(from: raw)
    }
}
