import Foundation

/// Optimistic mutations (§3.6 algorithm) and the offline queue (§5).
extension ShowStore {
    /// The patch and optimistic row are always derived from the store's current row, not the caller's
    /// (possibly stale) copy, so e.g. a star cleared by an earlier mutation still yields `isStarred: false` (D2).
    public func setStatus(_ status: ShowStatus, for show: Show) async {
        let current = self.show(withID: show.id) ?? show
        await applyPatch(
            ShowPatch.status(status, for: current), to: current,
            optimistic: current.withStatus(status, now: clock.now),
            summary: "Marked \(current.title) as \(status.displayName)"
        )
    }

    public func setWatcher(_ watcher: Watcher, for show: Show) async {
        let current = self.show(withID: show.id) ?? show
        await applyPatch(
            ShowPatch.watcher(watcher, for: current), to: current,
            optimistic: current.withWatcher(watcher),
            summary: "Moved \(current.title) to \(watcher.displayName)"
        )
    }

    public func setStarred(_ isStarred: Bool, for show: Show) async {
        let current = self.show(withID: show.id) ?? show
        if isStarred && !current.isStarEligible { return }
        await applyPatch(
            ShowPatch.starred(isStarred, for: current), to: current,
            optimistic: current.withStarred(isStarred, now: clock.now),
            summary: isStarred ? "Starred \(current.title)" : "Unstarred \(current.title)"
        )
    }

    /// Star from anywhere: a show that can't hold a star (Done, Waiting for Next Season) moves to Up Next first,
    /// so "I want to watch this next" is one action on every screen.
    public func star(_ show: Show) async {
        let current = self.show(withID: show.id) ?? show
        if !current.isStarEligible {
            await setStatus(.upNext, for: current)
            guard self.show(withID: show.id)?.isStarEligible == true else { return }
        }
        await setStarred(true, for: current)
    }

    /// `date` is yyyy-MM-dd, or nil to clear the return date.
    public func setReturnDate(_ date: String?, for show: Show) async {
        let current = self.show(withID: show.id) ?? show
        await applyPatch(
            ShowPatch.returnDate(date, for: current), to: current,
            optimistic: current.withReturnDate(date),
            summary: date == nil ? "Cleared the return date for \(current.title)" : "Set the return date for \(current.title)"
        )
    }

    public func retry(_ retry: StoreError.Retry) async {
        switch retry {
        case .refresh:
            await refresh(.manual)
        case .patch(let patch, let showID):
            guard let show = show(withID: showID) else { return }
            dismissError()
            await applyPatch(patch, to: show, optimistic: show.applying(patch, now: clock.now), summary: "Updated \(show.title)")
        }
    }

    /// Deletes the show server-side and drops it from `shows` optimistically. Not queued offline (the row is
    /// removed without a way to coalesce it with patches); refused while offline or while the row has a
    /// pending mutation. Returns true when the delete was sent and succeeded.
    @discardableResult
    public func delete(_ show: Show) async -> Bool {
        let id = show.id
        guard let index = shows.firstIndex(where: { $0.id == id }) else { return false }
        let previous = shows[index]
        if !isOnline {
            lastError = StoreError(message: "You're offline. Reconnect to delete \(previous.title).", kind: .offline, retry: nil)
            return false
        }
        guard (pendingMutations[id] ?? 0) == 0 else { return false }

        var updated = shows
        updated.remove(at: index)
        setShows(updated)
        pendingMutations[id, default: 0] += 1
        mutationGeneration += 1
        emit(.showDeleted(showID: id, title: previous.title))

        do {
            try await api.deleteShow(previous)
            mutationGeneration += 1
            finishPending(id)
            expectedAfterReconcile[id] = nil
            await refresh(.afterMutation)
            return true
        } catch {
            if !shows.contains(where: { $0.id == id }) {
                var restored = shows
                restored.insert(previous, at: min(index, restored.count))
                setShows(restored)
            }
            finishPending(id)
            let message: String
            if case .httpStatus(_, let serverMessage?) = error {
                message = serverMessage
            } else if error == .offline {
                message = "You're offline. Reconnect to delete \(previous.title)."
            } else {
                message = "Couldn't delete \(previous.title)."
            }
            let storeError = StoreError(message: message, kind: error == .offline ? .offline : .mutation, retry: nil)
            lastError = storeError
            Log.store.error("Delete failed for \(previous.title, privacy: .public): \(String(describing: error), privacy: .public)")
            emit(.mutationFailed(storeError))
            await refresh(.afterMutation)
            return false
        }
    }

    // MARK: - Core algorithm

    func applyPatch(_ patch: ShowPatch, to show: Show, optimistic: Show, summary: String) async {
        let id = show.id
        guard let index = shows.firstIndex(where: { $0.id == id }) else { return }
        let previous = shows[index]

        if !isOnline {
            enqueueOffline(patch, showID: id, previous: previous, optimistic: optimistic, summary: summary)
            return
        }
        guard (pendingMutations[id] ?? 0) == 0 else { return }      // pending blocks double taps

        writeRow(optimistic, at: index)
        pendingMutations[id, default: 0] += 1
        mutationGeneration += 1
        emit(.mutationApplied(showID: id, summary: summary))

        do {
            try await api.patchShows([patch])
            mutationGeneration += 1          // a GET that began during the POST may predate it server-side (D12)
            finishPending(id)
            expectedAfterReconcile[id, default: [:]][patch.field] = patch
            if (pendingMutations[id] ?? 0) == 0 { await refresh(.afterMutation) }
        } catch {
            if error == .offline {
                // Keep the optimistic row and hand it to the queue; pending count carries over.
                offlineQueue.append(QueuedPatch(showID: id, patch: patch, previous: previous, optimistic: optimistic, summary: summary))
                pendingPatches = offlineQueue.map(\.patch)
                lastError = StoreError(message: "You're offline. \(summary) will sync when you reconnect.", kind: .offline, retry: .refresh)
                return
            }
            rollback(id: id, optimistic: optimistic, previous: previous)
            finishPending(id)
            failMutation(patch, showID: id, title: show.title, error: error)
            await refresh(.afterMutation)
        }
    }

    func writeRow(_ row: Show, at index: Int) {
        var updated = shows
        updated[index] = row
        setShows(updated)
    }

    /// Restores `previous` only if the row still holds our optimistic value.
    func rollback(id: Show.ID, optimistic: Show, previous: Show) {
        guard let index = shows.firstIndex(where: { $0.id == id }), shows[index] == optimistic else { return }
        writeRow(previous, at: index)
    }

    func finishPending(_ id: Show.ID) {
        guard let count = pendingMutations[id] else { return }
        if count <= 1 { pendingMutations[id] = nil } else { pendingMutations[id] = count - 1 }
    }

    func failMutation(_ patch: ShowPatch, showID: Show.ID, title: String, error: APIError) {
        let message: String
        if case .httpStatus(_, let serverMessage?) = error {
            message = serverMessage                                    // D4: `{error}` body surfaced
        } else {
            message = "Couldn't update \(title)."
        }
        let storeError = StoreError(message: message, kind: .mutation, retry: .patch(patch, showID: showID))
        lastError = storeError
        Log.store.error("Mutation failed for \(title, privacy: .public): \(String(describing: error), privacy: .public)")
        emit(.mutationFailed(storeError))
    }

    // MARK: - Offline queue (coalesced per {id, field}; later patch replaces earlier)

    func enqueueOffline(_ patch: ShowPatch, showID id: Show.ID, previous: Show, optimistic: Show, summary: String) {
        guard let index = shows.firstIndex(where: { $0.id == id }) else { return }
        if let existing = offlineQueue.firstIndex(where: { $0.showID == id && $0.patch.field == patch.field }) {
            offlineQueue[existing].patch = patch
            offlineQueue[existing].optimistic = optimistic
            offlineQueue[existing].summary = summary
        } else {
            offlineQueue.append(QueuedPatch(showID: id, patch: patch, previous: previous, optimistic: optimistic, summary: summary))
            pendingMutations[id, default: 0] += 1
        }
        pendingPatches = offlineQueue.map(\.patch)
        mutationGeneration += 1
        writeRow(optimistic, at: index)
        emit(.mutationApplied(showID: id, summary: summary))
    }

    func flushOfflineQueue() async {
        guard !offlineQueue.isEmpty else { return }
        let queue = offlineQueue
        offlineQueue = []
        pendingPatches = []
        var stillOffline: [QueuedPatch] = []
        for entry in queue {
            do {
                try await api.patchShows([entry.patch])
                mutationGeneration += 1      // same D12 guard as `applyPatch`
                expectedAfterReconcile[entry.showID, default: [:]][entry.patch.field] = entry.patch
                finishPending(entry.showID)
            } catch {
                if error == .offline {
                    stillOffline.append(entry)
                    continue
                }
                rollback(id: entry.showID, optimistic: entry.optimistic, previous: entry.previous)
                finishPending(entry.showID)
                failMutation(entry.patch, showID: entry.showID, title: entry.previous.title, error: error)
            }
        }
        offlineQueue = stillOffline
        pendingPatches = stillOffline.map(\.patch)
    }
}
