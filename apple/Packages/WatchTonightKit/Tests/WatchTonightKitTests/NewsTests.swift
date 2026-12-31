import Foundation
import Testing
@testable import WatchTonightKit

@Suite("News")
struct NewsTests {
    private let json = """
    {"latest":null,"videos":[
      {"date":"2026-11-21","title":"Over the Line","kicker":"Poland · November 20, 2026",
       "summary":"Three Russian weapons came down in Poland.","durationSec":94.3,
       "sources":[{"name":"AP via PBS NewsHour","url":"https://www.pbs.org/x"},{"name":"Al Jazeera"}],
       "videoUrl":"https://example.convex.cloud/api/storage/abc","posterUrl":"https://example.convex.cloud/api/storage/def",
       "captionsUrl":"https://example.convex.site/news/captions?date=2026-11-21","topStoryUrl":null},
      {"date":"2026-11-20","title":"Gone","summary":"File was pruned","durationSec":80,"sources":[],"videoUrl":null},
      {"title":"broken"}
    ]}
    """

    private func feed() throws -> NewsFeed {
        try JSONCoding.decoder().decode(NewsFeed.self, from: Data(json.utf8))
    }

    @Test func decodesAndDropsDaysWithoutAVideo() throws {
        let feed = try feed()
        #expect(feed.videos.count == 1)
        let v = try #require(feed.latest)
        #expect(v.title == "Over the Line")
        #expect(v.videoURL?.host() == "example.convex.cloud")
        #expect(v.sources.count == 2)
        #expect(v.sourcesLine == "AP via PBS NewsHour · Al Jazeera")
        #expect(v.durationLabel == "1:34")
    }

    @MainActor @Test func storeFallsBackToNewestDay() async throws {
        let api = MockNewsAPI(feed: try feed())
        let store = NewsStore(settings: AppSettings(defaults: TestEnv.defaults()), apiFactory: { _ in api })
        await store.load()
        #expect(store.phase == .loaded)
        store.selectedDate = "1999-01-01"
        #expect(store.current?.date == "2026-11-21")
    }

    @MainActor @Test func failedFirstLoadReportsError() async {
        let store = NewsStore(settings: AppSettings(defaults: TestEnv.defaults()), apiFactory: { _ in MockNewsAPI(feed: nil) })
        await store.load()
        if case .failed = store.phase {} else { Issue.record("expected failure, got \(store.phase)") }
    }
}

private struct MockNewsAPI: NewsAPIClient {
    let feed: NewsFeed?
    func fetchNews() async throws(APIError) -> NewsFeed {
        guard let feed else { throw APIError.offline }
        return feed
    }
}
