import Foundation

/// Optimistic local edits that mirror the server semantics of `patchShows` in `convex/shows.ts`.
public extension Show {
    /// `status` is stored as nil for `.watching` (server default). Bumps `statusChangedAt` to `now`
    /// and clears the star when the new status is not star-eligible.
    func withStatus(_ newStatus: ShowStatus, now: Date) -> Show {
        var copy = self
        copy.statusRaw = newStatus == .watching ? nil : newStatus.rawValue
        copy.statusChangedAt = now.timeIntervalSince1970 * 1000
        copy.sortOrder = nil
        if !newStatus.isStarEligible {
            copy.isStarred = nil
            copy.starredAt = nil
        }
        return copy
    }

    /// `watcher` is stored as nil for `.together` (server default).
    func withWatcher(_ newWatcher: Watcher) -> Show {
        var copy = self
        copy.watcherRaw = newWatcher == .together ? nil : newWatcher.rawValue
        return copy
    }

    func withStarred(_ starred: Bool, now: Date) -> Show {
        var copy = self
        copy.isStarred = starred ? true : nil
        copy.starredAt = starred ? now.timeIntervalSince1970 * 1000 : nil
        return copy
    }

    /// `nil` / `""` clears the date; the episode code is always cleared (see `ShowPatch.returnDate`).
    func withReturnDate(_ date: String?) -> Show {
        var copy = self
        copy.nextEpisodeAirDate = date.flatMap { $0.isEmpty ? nil : $0 }
        copy.nextEpisodeCode = nil
        return copy
    }

    /// Applies every field carried by `patch` (used to rebuild the optimistic row for a retry).
    func applying(_ patch: ShowPatch, now: Date) -> Show {
        var copy = self
        if let status = patch.status { copy = copy.withStatus(status, now: now) }
        if let watcher = patch.watcher { copy = copy.withWatcher(watcher) }
        if let starred = patch.isStarred { copy = copy.withStarred(starred, now: now) }
        if let progress = patch.progress { copy.progress = progress }
        if let hasNew = patch.hasNewEpisodes { copy.hasNewEpisodes = hasNew }
        if let airDate = patch.nextEpisodeAirDate { copy.nextEpisodeAirDate = airDate.isEmpty ? nil : airDate }
        if let code = patch.nextEpisodeCode { copy.nextEpisodeCode = code.isEmpty ? nil : code }
        return copy
    }

    /// `true` when this row reflects every field of `patch` (reconcile check after a mutation).
    func satisfies(_ patch: ShowPatch) -> Bool {
        if let status = patch.status, effectiveStatus != status { return false }
        if let watcher = patch.watcher, effectiveWatcher != watcher { return false }
        if let starred = patch.isStarred, effectiveIsStarred != starred { return false }
        if let progress = patch.progress, self.progress != progress { return false }
        if let hasNew = patch.hasNewEpisodes, hasNewEpisodes != hasNew { return false }
        if let airDate = patch.nextEpisodeAirDate, (nextEpisodeAirDate ?? "") != airDate { return false }
        if let code = patch.nextEpisodeCode, (nextEpisodeCode ?? "") != code { return false }
        return true
    }
}
