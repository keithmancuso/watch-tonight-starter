import Foundation
import Testing
@testable import WatchTonightKit

@Suite("Ratings")
struct RatingsTests {
    @Test func summaryAndSpokenForms() {
        var show = Show.make("a", status: .upNext)
        #expect(show.ratingsSummary == nil)
        #expect(show.ratingsSpoken == nil)
        show.rottenTomatoesScore = 92
        show.metacriticScore = 77.6
        #expect(show.ratingsSummary == "🍅 92% · MC 78")
        #expect(show.ratingsSpoken == "92 percent on Rotten Tomatoes, Metacritic 78")
        show.rottenTomatoesScore = nil
        #expect(show.ratingsSummary == "MC 78")
    }

    @Test func dedicatedScoreWinsOverLegacyProgress() {
        var show = Show.make("a", status: .recommended, progress: "RT: 60% · MC: 50")
        #expect(show.ratingPercent == 60)
        show.rottenTomatoesScore = 85
        #expect(show.ratingPercent == 85)
    }

    @Test func cardCaptionLeadsWithRatingsOnlyForQueuedStatuses() {
        var queued = Show.make("q", status: .upNext, progress: "Not started")
        queued.rottenTomatoesScore = 90
        #expect(queued.cardCaption == "🍅 90%")
        #expect(queued.cardCaptionSpoken == "90 percent on Rotten Tomatoes")

        var watching = Show.make("w", status: .watching, progress: "S2 E3")
        watching.rottenTomatoesScore = 90
        #expect(watching.cardCaption == "S2 E3")
        #expect(watching.cardCaptionSpoken == "Season 2, Episode 3")

        var dated = Show.make("d", status: .upNext, airDate: "2099-01-05", code: "S2 E1")
        dated.metacriticScore = 70
        #expect(dated.cardCaption?.hasPrefix("Next: S2 E1") == true)

        let bare = Show.make("b", status: .upNext, progress: "Not started")
        #expect(bare.cardCaption == nil)
    }

    @Test func decodesScores() throws {
        let json = """
        {"_id":"x","_creationTime":1,"title":"T","service":"netflix","status":"up_next",
         "rottenTomatoesScore":88,"metacriticScore":71,"ratingsCheckedAt":1700000000000}
        """.data(using: .utf8)!
        let show = try JSONDecoder().decode(Show.self, from: json)
        #expect(show.rottenTomatoesScore == 88)
        #expect(show.metacriticScore == 71)
        #expect(show.ratingsCheckedAt == 1_700_000_000_000)
        let roundTrip = try JSONDecoder().decode(Show.self, from: JSONEncoder().encode(show))
        #expect(roundTrip == show)
    }
}
