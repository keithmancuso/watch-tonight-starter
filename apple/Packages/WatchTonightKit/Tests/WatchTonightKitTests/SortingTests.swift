import Foundation
import Testing
@testable import WatchTonightKit

@Suite("Sorting")
struct SortingTests {
    @Test func watchingOrder() {
        let shows = [
            Show.make("plain-new", created: 900, lastProgressAt: 50),
            Show.make("plain-old", created: 100, lastProgressAt: 50),
            Show.make("progress-recent", created: 100, lastProgressAt: 500),
            Show.make("star-old", created: 100, lastProgressAt: 10, starred: true, starredAt: 1),
            Show.make("star-new", created: 100, lastProgressAt: 5, starred: true, starredAt: 2),
            Show.make("no-progress", created: 2_000),
        ]
        let ids = ShowSorting.watching(shows.shuffled()).map(\.id)
        #expect(ids == ["star-new", "star-old", "progress-recent", "plain-new", "plain-old", "no-progress"])
    }

    @Test func byRecentTreatsNilAsZeroThenCreatedNewestThenTitle() {
        let a = Show.make("a", title: "Zeta", created: 10, lastProgressAt: nil)
        let b = Show.make("b", title: "Alpha", created: 10, lastProgressAt: nil)
        let c = Show.make("c", title: "Mid", created: 20, lastProgressAt: nil)
        let d = Show.make("d", title: "Done", created: 1, lastProgressAt: 1)
        let sorted = [a, b, c, d].sorted(by: ShowSorting.byRecent(\.lastProgressAt)).map(\.id)
        #expect(sorted == ["d", "c", "b", "a"])
    }

    @Test func waitingForNextEpisodeOrder() {
        let shows = [
            Show.make("undated-older", status: .waitingForNextEpisode, statusChangedAt: 100),
            Show.make("dated-late", status: .waitingForNextEpisode, airDate: "2027-01-15"),
            Show.make("undated-newer", status: .waitingForNextEpisode, statusChangedAt: 200),
            Show.make("dated-soon", status: .waitingForNextEpisode, airDate: "2026-09-04"),
            Show.make("dated-same-day", status: .waitingForNextEpisode, created: 2_000, statusChangedAt: 999, airDate: "2026-09-04"),
        ]
        let ids = ShowSorting.waitingForNextEpisode(shows).map(\.id)
        // Equal dates keep creation order (oldest first, web parity); undated fall back to statusChangedAt desc (D30).
        #expect(ids == ["dated-soon", "dated-same-day", "dated-late", "undated-newer", "undated-older"])
    }

    @Test func upNextStarredFirstThenNewest() {
        let shows = [
            Show.make("old", status: .upNext, created: 1),
            Show.make("new", status: .upNext, created: 3),
            Show.make("star", status: .upNext, created: 2, starred: true),
        ]
        #expect(ShowSorting.upNext(shows).map(\.id) == ["star", "new", "old"])
    }

    @Test func waitingForNextSeasonSoonestPremiereFirst() {
        let shows = [
            Show.make("undated-older", status: .waitingForNextSeason, statusChangedAt: 100),
            Show.make("dated-late", status: .waitingForNextSeason, airDate: "2027-07-09"),
            Show.make("undated-newer", status: .waitingForNextSeason, statusChangedAt: 200),
            Show.make("dated-soon", status: .waitingForNextSeason, airDate: "2026-11-05"),
        ]
        // Dated premieres first, soonest first; undated fall back to statusChangedAt desc.
        #expect(ShowSorting.waitingForNextSeason(shows).map(\.id) == ["dated-soon", "dated-late", "undated-newer", "undated-older"])
    }

    @Test func doneAndRecommendedOldestFirst() {
        let shows = [Show.make("b", created: 2), Show.make("a", created: 1), Show.make("c", created: 3)]
        #expect(ShowSorting.done(shows).map(\.id) == ["a", "b", "c"])
        #expect(ShowSorting.recommended(shows).map(\.id) == ["a", "b", "c"])
        let tie = [Show.make("x", title: "Zebra", created: 1), Show.make("y", title: "apple", created: 1)]
        #expect(ShowSorting.done(tie).map(\.id) == ["y", "x"])
    }

    @Test func listsBucketAndDetailSequences() throws {
        let shows = try Fixtures.liveShows()
        let lists = ShowLists(shows: shows, watcher: .together)
        #expect(lists.detailSequence(for: .watching) == lists.watching + lists.waitingForNextEpisode)
        #expect(lists.detailSequence(for: .next) == lists.upNext + lists.waitingForNextSeason)
        #expect(lists.detailSequence(for: .done) == lists.completed + lists.abandoned + lists.notInterested)
        #expect(lists.continueWatching == lists.detailSequence(for: .watching))
        #expect(lists.queued == lists.detailSequence(for: .next))
        #expect(lists.watching.first?.title == "Schitt's Creek")      // the only starred Together row
        #expect(lists.waitingForNextEpisode.map(\.title) == ["Dated Later", "Undated B", "Undated A"])
        #expect(ListTab.allCases.flatMap { lists.detailSequence(for: $0) }.allSatisfy { $0.effectiveWatcher == .together })
        #expect(lists.sectionCount(for: .watching) == 2)
        #expect(lists.count(for: .done) == lists.completed.count + lists.abandoned.count + lists.notInterested.count)
        #expect(lists.newestActivity != nil)
    }

    /// Recommended rows stay bucketed (Search / service screens) but no list tab surfaces them.
    @Test func recommendedRowsAreOffEveryTab() throws {
        let shows = try Fixtures.liveShows()
        let lists = ShowLists(shows: shows, watcher: .together)
        #expect(!lists.recommended.isEmpty)
        let onTabs = ListTab.allCases.flatMap { lists.detailSequence(for: $0) }
        #expect(onTabs.allSatisfy { $0.effectiveStatus != .recommended })
        #expect(ShowStatus.recommended.listTab == .next)
    }

    @Test func heroPagesAreStarredShowsAcrossWatchingAndNext() {
        let shows = [
            Show.make("starred-stale", status: .watching, lastProgressAt: 10, starred: true, starredAt: 100),
            Show.make("recent", status: .watching, created: 100, lastProgressAt: 900),
            Show.make("waiting-starred", status: .waitingForNextEpisode, lastProgressAt: 950, starred: true, starredAt: 300),
            Show.make("watching-starred-newest", status: .watching, lastProgressAt: 500, starred: true, starredAt: 200),
            Show.make("queued-starred", status: .upNext, lastProgressAt: 5_000, starred: true, starredAt: 400),
            Show.make("queued-plain", status: .upNext),
            Show.make("done-starred", status: .completed, starred: true, starredAt: 500),
        ]
        let lists = ShowLists(shows: shows, watcher: .together)
        // Tray order: Continue Watching (watching, then waiting for next episode) then Up Next; newest star first per bucket.
        #expect(lists.heroShows.map(\.id) == ["watching-starred-newest", "starred-stale", "waiting-starred", "queued-starred"])
        #expect(lists.heroShows.allSatisfy { $0.effectiveIsStarred })

        let unstarred = ShowLists(shows: [
            Show.make("older", status: .watching, created: 100),
            Show.make("newer", status: .upNext, created: 200),
        ], watcher: .together)
        #expect(unstarred.heroShows.isEmpty)
        #expect(ShowLists.empty.heroShows.isEmpty)
    }

    @Test func emptyLists() {
        let lists = ShowLists(shows: [Show.make("w", status: .watching)], watcher: .together)
        #expect(lists.recommended.isEmpty)
        #expect(!lists.isEmpty)
        #expect(ShowLists.empty.isEmpty)
    }

    @Test func newestActivityUsesAllShowsNotJustWatcher() {
        let shows = [
            Show.make("a", watcher: .together, created: 1_000, lastProgressAt: 2_000),
            Show.make("b", watcher: .riley, created: 1_000, statusChangedAt: 9_000_000),
        ]
        let lists = ShowLists(shows: shows, watcher: .together)
        #expect(lists.newestActivity == Date(timeIntervalSince1970: 9_000))
        #expect(lists.watching.count == 1)
    }
}
