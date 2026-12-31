import Foundation
import Testing
@testable import WatchTonightKit

@Suite("ImageURLSanitizer")
struct ImageURLSanitizerTests {
    @Test func flixsterDoubleSchemePassesThroughUnmodified() throws {
        let shows = try Fixtures.liveShows()
        let raw = try #require(shows.first { $0.title == "Rooster" }?.thumbnailUrl)
        #expect(raw.contains("/v2/https://"))
        let url = try #require(ImageURLSanitizer.url(from: raw))
        #expect(url.absoluteString == raw)                   // never rewritten (server 400s on percent-encoding)
        #expect(url.host() == "resizing.flixster.com")
        #expect(URLRequest(url: url).url?.absoluteString == raw)
        #expect(try #require(shows.first { $0.title == "Rooster" }).thumbnailURL == url)
    }

    @Test func emptyAndWhitespaceAreNil() {
        #expect(ImageURLSanitizer.url(from: "") == nil)
        #expect(ImageURLSanitizer.url(from: "   \n") == nil)
    }

    @Test func surroundingWhitespaceIsTrimmed() {
        #expect(ImageURLSanitizer.url(from: "  https://image.tmdb.org/t/p/w500/a.jpg \n")?.absoluteString == "https://image.tmdb.org/t/p/w500/a.jpg")
    }

    @Test func nonHTTPSchemesAreRejected() {
        #expect(ImageURLSanitizer.url(from: "javascript:alert(1)") == nil)
        #expect(ImageURLSanitizer.url(from: "data:image/png;base64,AAAA") == nil)
        #expect(ImageURLSanitizer.url(from: "file:///etc/passwd") == nil)
        #expect(ImageURLSanitizer.url(from: "ftp://example.com/a.png") == nil)
    }

    @Test func hostGateRejectsGarbage() {
        #expect(ImageURLSanitizer.url(from: "not a url") == nil)
        #expect(ImageURLSanitizer.url(from: "https://") == nil)
        #expect(ImageURLSanitizer.url(from: "/relative/path.jpg") == nil)
        #expect(ImageURLSanitizer.url(from: "http://example.com/a.jpg")?.scheme == "http")
    }

    @Test func everyFixtureThumbnailIsEitherEmptyOrValid() throws {
        for show in try Fixtures.liveShows() {
            if show.thumbnailUrl.isEmpty {
                #expect(show.thumbnailURL == nil)
            } else {
                #expect(show.thumbnailURL?.absoluteString == show.thumbnailUrl, "\(show.title)")
            }
        }
    }
}
