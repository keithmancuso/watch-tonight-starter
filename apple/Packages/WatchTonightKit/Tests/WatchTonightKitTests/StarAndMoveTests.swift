import Foundation
import Testing
@testable import WatchTonightKit

@Suite("Star & moves")
struct StarAndMoveTests {
    let now = Date(timeIntervalSince1970: 1_800_000_000)

    /// No star cap: any number of eligible shows may be starred per watcher; only eligibility gates the star.
    @Test func starEligibilityOnly() {
        let all = [
            Show.make("s1", status: .watching, starred: true),
            Show.make("s2", status: .upNext, starred: true),
            Show.make("s3", status: .waitingForNextSeason, starred: true),
            Show.make("plain", status: .watching),
            Show.make("done", status: .completed),
        ]
        let lists = ShowLists(shows: all, watcher: .together)
        #expect(lists.watching.first?.id == "s1")                               // starred still sorts first
        #expect(all[3].isStarEligible)
        #expect(!all[4].isStarEligible)
        #expect(lists.watching.map(\.id) == ["s1", "plain"])
    }

    @Test func withStatusClearsStarAndBumpsStatusChangedAt() {
        let show = Show.make("s", status: .watching, starred: true, starredAt: 5)
        let done = show.withStatus(.completed, now: now)
        #expect(done.statusRaw == "completed")
        #expect(done.isStarred == nil && done.starredAt == nil)
        #expect(done.statusChangedAt == now.timeIntervalSince1970 * 1000)
        #expect(done.sortOrder == nil)
        let upNext = show.withStatus(.upNext, now: now)
        #expect(upNext.isStarred == true && upNext.starredAt == 5)
        let watching = upNext.withStatus(.watching, now: now)
        #expect(watching.statusRaw == nil && watching.effectiveStatus == .watching)
    }

    @Test func withWatcherAndWithStarred() {
        let show = Show.make("s", status: .upNext, watcher: .alex)
        #expect(show.withWatcher(.together).watcherRaw == nil)
        #expect(show.withWatcher(.riley).watcherRaw == "riley")
        let starred = show.withStarred(true, now: now)
        #expect(starred.isStarred == true && starred.starredAt == now.timeIntervalSince1970 * 1000)
        let unstarred = starred.withStarred(false, now: now)
        #expect(unstarred.isStarred == nil && unstarred.starredAt == nil)
    }

    @Test func applyingAndSatisfies() {
        let show = Show.make("s", status: .watching, starred: true)
        let patch = ShowPatch.status(.abandoned, for: show)
        let applied = show.applying(patch, now: now)
        #expect(applied.effectiveStatus == .abandoned && !applied.effectiveIsStarred)
        #expect(applied.satisfies(patch))
        #expect(!show.satisfies(patch))
        #expect(show.satisfies(ShowPatch.watcher(.together, for: show)))
    }

    @Test func returnDateApplyingAndSatisfies() {
        let show = Show.make("w", status: .waitingForNextSeason, airDate: "2026-11-05", code: "S3 E1")
        let set = ShowPatch.returnDate("2027-01-17", for: show)
        let applied = show.applying(set, now: now)
        #expect(applied.nextEpisodeAirDate == "2027-01-17" && applied.nextEpisodeCode == nil)
        #expect(applied == show.withReturnDate("2027-01-17"))
        #expect(applied.satisfies(set) && !show.satisfies(set))
        let cleared = applied.applying(.returnDate(nil, for: applied), now: now)
        #expect(cleared.nextEpisodeAirDate == nil && cleared.satisfies(.returnDate(nil, for: applied)))
    }

    /// Star from anywhere (2026-11-22): a show that can't hold a star moves to Up Next, then gets the star.
    @MainActor @Test func starMovesDoneShowsToUpNext() async {
        let h = StoreHarness(api: MockAPI(shows: [
            Show.make("done", title: "Done Show", status: .completed),
            Show.make("watch", title: "Watch Show", status: .watching),
        ]))
        await h.store.start()
        await h.store.star(h.store.show(withID: "done")!)
        #expect(h.store.show(withID: "done")?.effectiveStatus == .upNext)
        #expect(h.store.show(withID: "done")?.effectiveIsStarred == true)
        await h.store.star(h.store.show(withID: "watch")!)
        #expect(h.store.show(withID: "watch")?.effectiveStatus == .watching)        // eligible: stays put
        #expect(h.store.show(withID: "watch")?.effectiveIsStarred == true)
    }

    @Test func actionMenuListsEveryLiveStatus() {
        #expect(Set(ShowStatus.actionMenuOrder) == Set(ShowStatus.allCases).subtracting([.recommended]))
        #expect(ShowStatus.completed.menuName == "Completed (Already Watched)")
    }
}
