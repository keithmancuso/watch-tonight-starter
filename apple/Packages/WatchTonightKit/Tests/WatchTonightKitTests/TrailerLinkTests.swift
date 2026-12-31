import Foundation
import Testing
@testable import WatchTonightKit

@Suite("TrailerLink")
struct TrailerLinkTests {
    @Test(arguments: [
        ("https://www.youtube.com/watch?v=L00r5BGgP64", "L00r5BGgP64"),
        ("https://youtube.com/watch?feature=share&v=1f1lYUZ0WTw", "1f1lYUZ0WTw"),
        ("https://m.youtube.com/watch?v=6flC0y-2iFw&t=10s", "6flC0y-2iFw"),
        ("https://youtu.be/PsvUvqXoTpE", "PsvUvqXoTpE"),
        ("https://youtu.be/PsvUvqXoTpE?si=abc", "PsvUvqXoTpE"),
        ("https://www.youtube.com/shorts/u4QLVbn4x-s", "u4QLVbn4x-s"),
        ("https://www.youtube.com/embed/DkVepshZhGc?rel=0", "DkVepshZhGc"),
        ("https://www.youtube-nocookie.com/embed/DkVepshZhGc", "DkVepshZhGc"),
        ("https://www.youtube.com/live/ujupEUFDm3E", "ujupEUFDm3E"),
        ("  https://www.youtube.com/watch?v=wtJPe1ksS6E  ", "wtJPe1ksS6E"),
    ])
    func extractsVideoID(input: String, expected: String) {
        #expect(TrailerLink.videoID(from: input) == expected)
    }

    @Test(arguments: [
        "",
        "https://vimeo.com/12345",
        "https://www.youtube.com/",
        "https://www.youtube.com/channel/UCabc",
        "https://www.youtube.com/watch?v=bad id with spaces",
        "https://notyoutube.com/watch?v=abc",
        "not a url",
    ])
    func rejectsNonYouTube(input: String) {
        #expect(TrailerLink.videoID(from: input) == nil)
    }

    @Test func builtURLs() {
        #expect(TrailerLink.embedURL(id: "abc_-123").absoluteString == "https://www.youtube-nocookie.com/embed/abc_-123?rel=0&playsinline=1")
        #expect(TrailerLink.watchURL(id: "abc").absoluteString == "https://www.youtube.com/watch?v=abc")
        #expect(TrailerLink.appURL(id: "abc").absoluteString == "youtube://www.youtube.com/watch?v=abc")
        #expect(TrailerLink.tvAppURL(id: "abc").absoluteString == "youtube://watch/abc")
        #expect(TrailerLink.videoID(from: TrailerLink.embedURL(id: "abc").absoluteString) == "abc")
    }

    /// The inline player wraps the embed in an iframe on an https page so YouTube sees a Referer (error 153).
    @Test func embedPageWrapsIframeWithOrigin() {
        let html = TrailerLink.embedHTML(id: "abc_-123")
        #expect(html.contains("<iframe src=\"https://www.youtube-nocookie.com/embed/abc_-123?rel=0&playsinline=1&autoplay=1&origin=https://tv.example.com\""))
        #expect(html.contains("allow=\"autoplay; encrypted-media; picture-in-picture; fullscreen\""))
        #expect(TrailerLink.embedPageBaseURL.scheme == "https")
    }

    @Test func everyFixtureTrailerResolves() throws {
        for show in try Fixtures.liveShows() {
            guard let trailer = show.trailerUrl, !trailer.isEmpty else { continue }
            #expect(TrailerLink.videoID(from: trailer) != nil, "\(show.title): \(trailer)")
        }
    }
}
