import Foundation
import Testing
@testable import WatchTonightKit

@Suite("Search")
struct SearchTests {
    @Test func matchesTitleServiceProgressAndStatus() throws {
        let shows = try Fixtures.liveShows()
        let lists = ShowLists(shows: shows, watcher: .riley)
        #expect(lists.filtered(query: "shogun").upNext.map(\.title) == ["Shōgun"])       // diacritic-insensitive
        #expect(lists.filtered(query: "SHŌGUN").upNext.count == 1)                         // case-insensitive
        let together = ShowLists(shows: shows, watcher: .together)
        let byService = together.filtered(query: "prime video")
        #expect(!byService.isEmpty)
        #expect(ListTab.allCases.flatMap { byService.detailSequence(for: $0) }.allSatisfy { $0.service == "prime" })
        let byStatus = together.filtered(query: "waiting for next episode")
        #expect(byStatus.waitingForNextEpisode.count == together.waitingForNextEpisode.count)
        #expect(byStatus.upNext.isEmpty)
        let sample = try #require(together.upNext.first { $0.displayProgress != nil })
        let byProgress = together.filtered(query: sample.progress)
        #expect(byProgress.upNext.contains(sample))
        #expect(ListTab.allCases.flatMap { byProgress.detailSequence(for: $0) }.allSatisfy { $0.progress.localizedStandardContains(sample.progress) })
        #expect(together.filtered(query: "   ").upNext.count == together.upNext.count)    // blank → everything
        #expect(together.filtered(query: "zzzz-no-match").isEmpty)
    }

    @Test func serviceChipFilter() throws {
        let shows = try Fixtures.liveShows()
        let lists = ShowLists(shows: shows, watcher: .together)
        let chips = lists.filtered(query: "", services: ["netflix", "max"])
        let all = ListTab.allCases.flatMap { chips.detailSequence(for: $0) }
        #expect(!all.isEmpty)
        #expect(all.allSatisfy { $0.service == "netflix" || $0.service == "max" })
        #expect(chips.watcher == .together && chips.excludedUnknownCount == lists.excludedUnknownCount)
    }

    @Test func matchesHelper() {
        let show = Show.make("x", title: "Café Society", service: "appletv", status: .upNext, progress: "RT: 80%")
        #expect(ShowSearch.matches(show, query: "cafe"))
        #expect(ShowSearch.matches(show, query: "apple tv"))
        #expect(ShowSearch.matches(show, query: "up next"))
        #expect(ShowSearch.matches(show, query: "80%"))
        #expect(!ShowSearch.matches(show, query: "netflix"))
        #expect(ShowSearch.filter([show], query: "society").count == 1)
    }
}
