import Foundation

/// YouTube URL helpers shared by the trailer button, inline embed, and the tvOS `youtube://` link.
public enum TrailerLink {
    /// YouTube App Store product page (tvOS fallback when the app is not installed).
    public static let youTubeAppStoreURL = URL(string: "https://apps.apple.com/us/app/id544007664")!

    /// Video id from `watch?v=`, `youtu.be/{id}`, `/shorts/{id}`, `/embed/{id}`, `/live/{id}`, `/v/{id}`
    /// on youtube.com, m.youtube.com, music.youtube.com, youtube-nocookie.com, and youtu.be.
    public static func videoID(from raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let components = URLComponents(string: trimmed),
              let host = components.host?.lowercased() else { return nil }
        let isYouTubeHost = host == "youtu.be" || Self.isHost(host, "youtube.com") || Self.isHost(host, "youtube-nocookie.com")
        guard isYouTubeHost else { return nil }

        if let v = components.queryItems?.first(where: { $0.name == "v" })?.value, isValid(v) {
            return v
        }
        let parts = components.path.split(separator: "/").map(String.init)
        if host == "youtu.be" {
            return parts.first.flatMap { isValid($0) ? $0 : nil }
        }
        let prefixes: Set<String> = ["shorts", "embed", "live", "v"]
        if parts.count >= 2, prefixes.contains(parts[0]), isValid(parts[1]) {
            return parts[1]
        }
        return nil
    }

    /// Privacy-enhanced embed for the inline `WebView`.
    public static func embedURL(id: String) -> URL {
        URL(string: "https://www.youtube-nocookie.com/embed/\(id)?rel=0&playsinline=1")!
    }

    /// Origin the inline player pretends to be embedded on. YouTube refuses embeds that arrive without an HTTP
    /// Referer ("Video player configuration error, 153"), which is what a `WebPage` gets when it loads the
    /// embed URL top-level; wrapping it in an `<iframe>` served from this base URL supplies one.
    public static let embedPageBaseURL = URL(string: "https://tv.example.com/")!

    /// Minimal page hosting the embed in a full-bleed iframe. Load with `WebPage.load(html:baseURL:)` and
    /// `embedPageBaseURL`. `autoplay=1` starts the video, since the user already tapped a native play button.
    public static func embedHTML(id: String) -> String {
        var components = URLComponents(url: embedURL(id: id), resolvingAgainstBaseURL: false)!
        components.queryItems = (components.queryItems ?? []) + [
            URLQueryItem(name: "autoplay", value: "1"),
            URLQueryItem(name: "origin", value: "https://tv.example.com"),
        ]
        let src = components.url!.absoluteString
        return """
        <!doctype html>
        <html><head>
        <meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1, maximum-scale=1, user-scalable=no">
        <style>html,body{margin:0;height:100%;background:#000;overflow:hidden}iframe{position:absolute;inset:0;width:100%;height:100%;border:0}</style>
        </head><body>
        <iframe src="\(src)" title="Trailer" allow="autoplay; encrypted-media; picture-in-picture; fullscreen" allowfullscreen playsinline></iframe>
        </body></html>
        """
    }

    public static func watchURL(id: String) -> URL {
        URL(string: "https://www.youtube.com/watch?v=\(id)")!
    }

    /// `youtube://www.youtube.com/watch?v={id}` (iOS/visionOS app scheme).
    public static func appURL(id: String) -> URL {
        URL(string: "youtube://www.youtube.com/watch?v=\(id)")!
    }

    /// `youtube://watch/{id}` — the form the old tvOS app used (ported byte-for-byte).
    public static func tvAppURL(id: String) -> URL {
        URL(string: "youtube://watch/\(id)")!
    }

    /// Exact host or a subdomain of it (so "notyoutube.com" is rejected).
    private static func isHost(_ host: String, _ domain: String) -> Bool {
        host == domain || host.hasSuffix(".\(domain)")
    }

    /// YouTube ids are 11 URL-safe characters; be lenient on length but strict on the alphabet.
    private static func isValid(_ id: String) -> Bool {
        !id.isEmpty && id.count <= 64 && id.allSatisfy { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }
    }
}
