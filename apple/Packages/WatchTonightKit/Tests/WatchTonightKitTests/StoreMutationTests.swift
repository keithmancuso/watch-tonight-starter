import Foundation
import Testing
@testable import WatchTonightKit

@Suite("ShowStore mutations")
@MainActor
struct StoreMutationTests {
    private func harness(_ shows: [Show] = [Show.make("a", title: "Alpha", status: .watching), Show.make("b", title: "Beta", status: .recommended)], online: Bool = true) async -> StoreHarness {
        let h = StoreHarness(api: MockAPI(shows: shows), online: online)
        await h.store.start()
        return h
    }

    @Test func successAppliesOptimisticallyThenReconciles() async throws {
        let h = await harness()
        let alpha = try #require(h.store.show(withID: "a"))
        await h.store.setStatus(.completed, for: alpha)
        #expect(h.store.show(withID: "a")?.effectiveStatus == .completed)
        #expect(h.store.pendingMutations.isEmpty)
        #expect(h.store.lastError == nil)
        #expect(h.store.lastEvent?.kind == .refreshed)                  // reconcile refresh ran
        #expect(await h.api.fetchCount == 2)
        let calls = await h.api.patchCalls
        #expect(calls == [[ShowPatch(title: "Alpha", service: "netflix", status: .completed)]])
        #expect(h.store.lists.completed.map(\.id) == ["a"] && h.store.lists.watching.isEmpty)
    }

    @Test func failureRollsBackSurfacesServerErrorAndReconciles() async throws {
        let h = await harness()
        await h.api.set(patchError: .httpStatus(409, message: "You can star up to 2 shows for this watcher."))
        let alpha = try #require(h.store.show(withID: "a"))
        var events: [StoreEvent.Kind] = []
        await h.store.setStarred(true, for: alpha)
        events.append(h.store.lastEvent!.kind)
        #expect(h.store.show(withID: "a")?.effectiveIsStarred == false)          // rolled back
        #expect(h.store.lastError?.kind == .mutation)
        #expect(h.store.lastError?.message == "You can star up to 2 shows for this watcher.")
        #expect(h.store.lastError?.retry == .patch(ShowPatch.starred(true, for: alpha), showID: "a"))
        #expect(h.store.pendingMutations.isEmpty)
        #expect(await h.api.fetchCount == 2)                                      // reconcile after failure
        #expect(events == [.refreshed])                                           // last event is the reconcile

        await h.api.set(patchError: .httpStatus(500, message: nil))
        await h.store.setStatus(.abandoned, for: alpha)
        #expect(h.store.lastError?.message == "Couldn't update Alpha.")           // opaque 500 → generic copy

        await h.api.set(patchError: nil)
        await h.store.retry(h.store.lastError!.retry!)
        #expect(h.store.show(withID: "a")?.effectiveStatus == .abandoned && h.store.lastError == nil)
    }

    @Test func mutationFailedEventCarriesError() async throws {
        let h = await harness()
        await h.api.set(patchError: .httpStatus(409, message: "nope"))
        await h.api.hold(fetches: true)                                           // keep the reconcile from overwriting lastEvent
        let alpha = try #require(h.store.show(withID: "a"))
        let task = Task { await h.store.setStatus(.upNext, for: alpha) }
        #expect(await waitUntil {
            if case .mutationFailed(let error)? = h.store.lastEvent?.kind { return error.message == "nope" }
            return false
        })
        await h.api.hold(fetches: false)
        await task.value
    }

    @Test func pendingBlocksDoubleTaps() async throws {
        let h = await harness()
        await h.api.hold(patches: true)
        let alpha = try #require(h.store.show(withID: "a"))
        let first = Task { await h.store.setStatus(.upNext, for: alpha) }
        #expect(await waitUntil { h.store.pendingMutations["a"] == 1 })
        await h.store.setStatus(.completed, for: alpha)                           // ignored while pending
        #expect(h.store.show(withID: "a")?.effectiveStatus == .upNext)
        await h.api.hold(patches: false)
        await first.value
        #expect(await h.api.patchCalls.count == 1)
        #expect(h.store.pendingMutations.isEmpty)
    }

    @Test func staleFetchDiscardedMidMutation() async throws {
        let h = await harness()
        await h.api.hold(fetches: true)
        let refresh = Task { await h.store.refresh(.timer) }                      // suspended inside fetchShows
        #expect(await waitUntilAsync { await h.api.heldFetchCount == 1 })
        let alpha = try #require(h.store.show(withID: "a"))
        await h.api.hold(patches: true)
        let mutation = Task { await h.store.setStatus(.completed, for: alpha) }
        #expect(await waitUntilAsync { await h.api.heldPatchCount == 1 })
        await h.api.releasePatches()                                              // server now has the change
        #expect(await waitUntil { h.store.pendingMutations.isEmpty })
        await h.api.hold(fetches: false)                                          // stale payload (fetched before the patch) arrives
        await refresh.value
        await mutation.value
        #expect(h.store.show(withID: "a")?.effectiveStatus == .completed)         // stale payload did not revert the row
        #expect(h.store.lastError == nil)
        #expect(await h.api.fetchCount >= 3)                                      // launch + stale + refreshAgain pass
    }

    /// F8: a GET that STARTS while a POST is in flight carries pre-POST rows; it must be discarded, not reconciled.
    @Test func fetchStartedDuringPatchIsDiscarded() async throws {
        let h = await harness()
        let alpha = try #require(h.store.show(withID: "a"))
        await h.api.hold(patches: true)
        let mutation = Task { await h.store.setStatus(.completed, for: alpha) }
        #expect(await waitUntilAsync { await h.api.heldPatchCount == 1 })
        await h.api.hold(fetches: true, snapshotAtCall: true)                     // server serialises pre-POST rows
        let refresh = Task { await h.store.refresh(.timer) }
        #expect(await waitUntilAsync { await h.api.heldFetchCount == 1 })
        await h.api.releasePatches()                                              // POST lands first
        #expect(await waitUntil { h.store.pendingMutations.isEmpty })
        await h.api.hold(fetches: false)                                          // then the stale GET arrives
        await refresh.value
        await mutation.value
        #expect(h.store.show(withID: "a")?.effectiveStatus == .completed)
        #expect(h.store.lastError == nil)                                         // no false "Server did not apply"
        #expect(h.store.lastEvent?.kind == .refreshed)
        #expect(await h.api.fetchCount >= 3)                                      // launch + discarded + re-run
    }

    /// F3: the patch and optimistic row come from the store's current row, not the caller's stale copy.
    @Test func mutationUsesCurrentRowNotCallerCopy() async throws {
        let h = await harness([Show.make("s1", title: "Star", status: .watching, watcher: .alex, starred: true)])
        let stale = try #require(h.store.show(withID: "s1"))                      // starred, alex
        await h.store.setStarred(false, for: stale)
        await h.store.setWatcher(.riley, for: stale)
        #expect(h.store.show(withID: "s1")?.effectiveIsStarred == false)
        await h.api.hold(patches: true)
        let task = Task { await h.store.setStatus(.completed, for: stale) }       // caller still holds the starred/alex copy
        #expect(await waitUntilAsync { await h.api.heldPatchCount == 1 })
        let optimistic = try #require(h.store.show(withID: "s1"))
        #expect(optimistic.effectiveStatus == .completed && optimistic.effectiveWatcher == .riley)   // built from the current row
        await h.api.hold(patches: false)
        await task.value
        let sent = try #require(await h.api.patchCalls.last?.first)
        #expect(sent.status == .completed && sent.isStarred == nil)               // star already cleared → no isStarred:false
        #expect(h.store.lastError == nil)
    }

    /// F9: connectivity edges during the reconnect refresh are observed, so a patch queued then is still flushed.
    @Test func networkEdgesDuringReconnectRefreshAreNotLost() async throws {
        let h = await harness()
        await h.api.hold(fetches: true)
        h.network.setSimulatedOnline(false)
        #expect(await waitUntil { h.store.lastEvent?.kind == .wentOffline })
        h.network.setSimulatedOnline(true)                                        // reconnect refresh now stuck in the held fetch
        #expect(await waitUntilAsync { await h.api.heldFetchCount == 1 })
        h.network.setSimulatedOnline(false)
        #expect(await waitUntil { h.store.lastEvent?.kind == .wentOffline })
        await h.store.setStatus(.completed, for: h.store.show(withID: "a")!)      // queued offline
        #expect(h.store.pendingPatches.count == 1)
        h.network.setSimulatedOnline(true)
        #expect(await waitUntil { h.store.pendingPatches.isEmpty })               // flushed while the first refresh is still held
        #expect(await h.api.patchCalls.count == 1)
        await h.api.hold(fetches: false)
        #expect(await waitUntil { h.store.pendingMutations.isEmpty && h.store.refreshing == nil })
        #expect(h.store.show(withID: "a")?.effectiveStatus == .completed)
        #expect(h.store.lastError == nil)
    }

    @Test func silentServerNoOpSurfacesAsFailure() async throws {
        let h = await harness()
        await h.api.set(applyPatches: false)                                      // server "accepts" but changes nothing
        let alpha = try #require(h.store.show(withID: "a"))
        await h.store.setStatus(.completed, for: alpha)
        #expect(h.store.show(withID: "a")?.effectiveStatus == .watching)           // reconcile restored server truth
        #expect(h.store.lastError?.kind == .mutation)
        #expect(h.store.lastError?.message.hasPrefix("Server did not apply the change") == true)
    }

    @Test func statusChangesPatchInOrder() async throws {
        let h = await harness()
        let beta = try #require(h.store.show(withID: "b"))
        await h.store.setStatus(.completed, for: beta)
        #expect(h.store.show(withID: "b")?.effectiveStatus == .completed)
        await h.store.setStatus(.upNext, for: h.store.show(withID: "b")!)
        #expect(h.store.show(withID: "b")?.effectiveStatus == .upNext)
        await h.store.setStatus(.notInterested, for: h.store.show(withID: "b")!)
        #expect(h.store.show(withID: "b")?.effectiveStatus == .notInterested)
        #expect(h.store.lists.recommended.isEmpty)
        let statuses = await h.api.patchCalls.compactMap { $0.first?.status }
        #expect(statuses == [.completed, .upNext, .notInterested])
    }

    @Test func deleteRemovesRowAndCallsAPI() async throws {
        let h = await harness()
        let alpha = try #require(h.store.show(withID: "a"))
        let deleted = await h.store.delete(alpha)
        #expect(deleted)
        #expect(h.store.show(withID: "a") == nil)
        #expect(h.store.pendingMutations.isEmpty)
        #expect(h.store.lastError == nil)
        #expect(await h.api.deleteCalls.map(\.id) == ["a"])
        if case .showDeleted(let id, _)? = h.store.lastEvent?.kind { #expect(id == "a") } else {
            // the refresh after the delete may emit `.refreshed` last; the deletion event still fired
            #expect(h.store.shows.map(\.id) == ["b"])
        }
    }

    @Test func deleteFailureRestoresRow() async throws {
        let h = await harness()
        await h.api.set(deleteError: .httpStatus(409, message: "Show not found: Alpha (netflix)"))
        let alpha = try #require(h.store.show(withID: "a"))
        let deleted = await h.store.delete(alpha)
        #expect(!deleted)
        #expect(h.store.show(withID: "a") != nil)
        #expect(h.store.pendingMutations.isEmpty)
        #expect(h.store.lastError?.message == "Show not found: Alpha (netflix)")
    }

    @Test func deleteIsRefusedOffline() async throws {
        let h = await harness(online: false)
        let alpha = try #require(h.store.show(withID: "a"))
        let deleted = await h.store.delete(alpha)
        #expect(!deleted)
        #expect(h.store.show(withID: "a") != nil)
        #expect(h.store.lastError?.kind == .offline)
        #expect(await h.api.deleteCalls.isEmpty)
    }

    @Test func starringHasNoCapButRequiresEligibility() async throws {
        let h = await harness([
            Show.make("s1", status: .watching, starred: true),
            Show.make("s2", status: .upNext, starred: true),
            Show.make("p", status: .watching),
            Show.make("d", status: .completed),
        ])
        await h.store.setStarred(true, for: h.store.show(withID: "p")!)
        #expect(h.store.show(withID: "p")?.effectiveIsStarred == true)        // third star for the same watcher
        #expect(await h.api.patchCalls.count == 1)
        await h.store.setStarred(true, for: h.store.show(withID: "d")!)
        #expect(h.store.show(withID: "d")?.effectiveIsStarred != true)        // completed shows can't be starred
        #expect(await h.api.patchCalls.count == 1)
    }

    @Test func statusChangeOnStarredShowSendsIsStarredFalse() async throws {
        let h = await harness([Show.make("s1", title: "Star", status: .watching, starred: true)])
        await h.store.setStatus(.completed, for: h.store.show(withID: "s1")!)
        let sent = try #require(await h.api.patchCalls.first?.first)
        #expect(sent.status == .completed && sent.isStarred == false)
        #expect(h.store.show(withID: "s1")?.effectiveIsStarred == false)
    }

    @Test func offlineQueueCoalescesPerFieldAndFlushesOnReconnect() async throws {
        let h = await harness(online: false)
        #expect(!h.store.isOnline)
        let alpha = try #require(h.store.show(withID: "a"))
        await h.store.setStatus(.upNext, for: alpha)
        await h.store.setStatus(.completed, for: h.store.show(withID: "a")!)      // replaces the earlier status patch
        await h.store.setWatcher(.alex, for: h.store.show(withID: "a")!)
        #expect(h.store.pendingPatches.count == 2)
        #expect(h.store.pendingPatches.first?.status == .completed)
        #expect(h.store.pendingPatches.last?.watcher == .alex)
        #expect(h.store.pendingMutations["a"] == 2)
        #expect(h.store.show(withID: "a")?.effectiveStatus == .completed)
        #expect(h.store.show(withID: "a")?.effectiveWatcher == .alex)
        #expect(await h.api.patchCalls.isEmpty)
        guard case .mutationApplied("a", _)? = h.store.lastEvent?.kind else { Issue.record("expected mutationApplied"); return }

        h.network.setSimulatedOnline(true)
        #expect(await waitUntil { h.store.pendingPatches.isEmpty && h.store.pendingMutations.isEmpty })
        let calls = await h.api.patchCalls
        #expect(calls.count == 2)
        #expect(calls.flatMap { $0 }.map(\.field) == [.status, .watcher])
        #expect(await waitUntil { h.store.lastError == nil })
        #expect(h.store.show(withID: "a")?.effectiveStatus == .completed)
    }

    @Test func goingOfflineEmitsEventAndPersistentError() async throws {
        let h = await harness()
        h.network.setSimulatedOnline(false)
        #expect(await waitUntil { h.store.lastEvent?.kind == .wentOffline })
        #expect(h.store.lastError?.kind == .offline && !h.store.isOnline)
        h.network.setSimulatedOnline(true)
        #expect(await waitUntil { h.store.lastError == nil && h.store.isOnline })
    }

    @Test func dismissErrorClears() async throws {
        let h = await harness()
        await h.api.set(patchError: .httpStatus(409, message: "x"))
        await h.store.setWatcher(.riley, for: h.store.show(withID: "a")!)
        #expect(h.store.lastError != nil)
        h.store.dismissError()
        #expect(h.store.lastError == nil)
    }
}
