#if os(macOS)
import WebKit

/// `WebPage` factory for the inline trailer. macOS has no `mediaPlaybackBehavior` (inline playback is the only
/// mode), so the default configuration is used. Whole-file platform alternative.
enum DetailTrailerPage {
    static func make() -> WebPage {
        WebPage()
    }
}
#else
import WebKit

/// `WebPage` factory for the inline trailer. iOS/visionOS: allow inline playback so the embed does not jump to
/// full screen. Whole-file platform alternative.
enum DetailTrailerPage {
    static func make() -> WebPage {
        var configuration = WebPage.Configuration()
        configuration.mediaPlaybackBehavior = .allowsInlinePlayback
        return WebPage(configuration: configuration)
    }
}
#endif
