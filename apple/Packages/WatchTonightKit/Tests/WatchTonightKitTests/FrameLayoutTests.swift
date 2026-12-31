import Foundation
import Testing
@testable import WatchTonightKit

/// Kit pieces behind the iPhone layout that matches the Frame TV app (2026-12-29): YouTube row, live news, app links.
@Suite("Frame layout")
struct FrameLayoutTests {
    @Test func decodesYouTubeFeedAndHidesItUntilSignedIn() throws {
        let json = """
        {"configured":true,"connected":true,"error":null,"videos":[
          {"channelId":"UC1","channelTitle":"Wendover Productions","publishedAt":1798560022000,
           "thumbnailUrl":"https://i.ytimg.com/vi/CuWzr9_h_6E/hq720.jpg","title":"The World’s New Longest Flight",
           "url":"https://www.youtube.com/watch?v=CuWzr9_h_6E","videoId":"CuWzr9_h_6E","views":10540},
          {"title":"broken"}
        ]}
        """
        var feed = try JSONCoding.decoder().decode(YouTubeFeed.self, from: Data(json.utf8))
        #expect(feed.videos.count == 1)
        #expect(feed.visibleVideos.first?.channelTitle == "Wendover Productions")
        feed.connected = false
        #expect(feed.visibleVideos.isEmpty)
    }

    @Test func youTubeAgoLabels() {
        let video = YouTubeVideo(videoId: "x", title: "t", channelTitle: "c", publishedAt: 0)
        let start = video.publishedDate
        #expect(video.agoLabel(now: start) == "Just now")
        #expect(video.agoLabel(now: start.addingTimeInterval(12 * 60)) == "12 min ago")
        #expect(video.agoLabel(now: start.addingTimeInterval(3600)) == "1 hour ago")
        #expect(video.agoLabel(now: start.addingTimeInterval(30 * 3600)) == "Yesterday")
        #expect(video.agoLabel(now: start.addingTimeInterval(4 * 86400)) == "4 days ago")
    }

    @Test func parsesALiveStreamPage() {
        let html = #"""
        <meta name="title" content="KTVU FOX 2 &amp; Live"> ..."currentVideoEndpoint":{"clickTrackingParams":"abc","watchEndpoint":{"videoId":"rM8rkzxKZRs","x":1}}...
        "videoPrimaryInfoRenderer":{"title":{"runs":[{"text":"KTVU FOX 2 News \u0026 Weather 24/7"}]}} "is_viewed_live","value":"True"
        """#
        let parsed = LiveStreamPage.parse(html)
        #expect(parsed?.videoID == "rM8rkzxKZRs")
        #expect(parsed?.title == "KTVU FOX 2 News & Weather 24/7")
    }

    @Test func channelPageMeansNotLive() {
        let html = #""currentVideoEndpoint":{"watchEndpoint":{"videoId":"rM8rkzxKZRs"}} "is_viewed_live","value":"False""#
        #expect(LiveStreamPage.parse(html) == nil)
    }

    @Test func liveChannelListMatchesTheTV() {
        #expect(LiveNewsChannel.channels(in: .local).count == 5)
        #expect(LiveNewsChannel.channels(in: .national).count == 5)
        #expect(LiveNewsChannel.channels(in: .international).count == 9)
        #expect(LiveNewsChannel.all.allSatisfy { ($0.youtubeHandle != nil) != ($0.webURL != nil) })
    }

    @MainActor @Test func liveStoreCachesAndKeepsLastAnswerOnFailure() async {
        let page = #""currentVideoEndpoint":{"watchEndpoint":{"videoId":"rM8rkzxKZRs"}} "is_viewed_live","value":"True""#
        let calls = Counter()
        let store = LiveNewsStore(clock: ManualClock(), fetch: { _ in
            if await calls.next() > 1 { throw URLError(.notConnectedToInternet) }
            return page
        })
        let ktvu = LiveNewsChannel.all[0]
        #expect(await store.resolve(ktvu, force: false)?.videoID == "rM8rkzxKZRs")
        #expect(await store.resolve(ktvu, force: false)?.isLive == true)       // cached, no second fetch
        #expect(await store.resolve(ktvu, force: true)?.videoID == "rM8rkzxKZRs") // fetch fails, last answer kept
        #expect(await calls.value == 2)
    }

    @Test func homePlansOpenTheAppThenItsSite() {
        let netflix = DeepLinkResolver.homePlan(for: .netflix, platform: .iOS)
        #expect(netflix.candidates.map(\.absoluteString) == ["nflx://www.netflix.com/browse", "https://www.netflix.com/browse"])
        #expect(DeepLinkResolver.homePlan(for: .paramount, platform: .iOS).candidates.count == 1)
        #expect(DeepLinkResolver.homePlan(for: .youtube, platform: .macOS).candidates.map(\.absoluteString) == ["https://www.youtube.com"])
        #expect(!DeepLinkResolver.QuickApp.allCases.map(\.rawValue).contains("hulu"))
        let spotify = DeepLinkResolver.homePlan(for: .spotify, platform: .iOS)
        #expect(spotify.candidates.map(\.absoluteString) == ["spotify://", "https://open.spotify.com"])
        #expect(DeepLinkResolver.QuickApp.spotify.appName == "Spotify")
        #expect(DeepLinkResolver.QuickApp.spotify.service == nil)
    }
}

private actor Counter {
    private(set) var value = 0
    func next() -> Int { value += 1; return value }
}

@Suite("Sports standings")
struct SportsStandingsTests {
    @Test func standingTextMatchesTheWebWords() {
        var team = SportsTeam(name: "Miami Heat", shortName: "Heat", abbreviation: "MIA", record: "20-12",
                              standing: .init(rank: 3, conference: "East"))
        #expect(team.standingText == "20-12 · 3rd in East")
        team.standing = .init(rank: 11, conference: "West")
        #expect(team.standingText == "20-12 · 11th in West")
        team.record = nil
        team.standing = .init(rank: 22, conference: "West")
        #expect(team.standingText == "22nd in West")
        #expect(SportsTeam(name: "C", shortName: "C", abbreviation: "C").standingText.isEmpty)
    }
}
