import Foundation

/// One element of the `POST /update-shows` `patches` array.
///
/// Keyed by `title` + `service` only (ARCHITECTURE O1: no `id` on the wire — the deployed backend
/// rejects unknown fields). Optional fields are omitted when nil.
public struct ShowPatch: Encodable, Hashable, Sendable {
    public var title: String
    public var service: String
    public var status: ShowStatus?
    public var watcher: Watcher?
    public var isStarred: Bool?
    public var progress: String?
    public var hasNewEpisodes: Bool?
    /// yyyy-MM-dd; `""` clears it server-side.
    public var nextEpisodeAirDate: String?
    /// `""` clears it server-side.
    public var nextEpisodeCode: String?

    public init(
        title: String,
        service: String,
        status: ShowStatus? = nil,
        watcher: Watcher? = nil,
        isStarred: Bool? = nil,
        progress: String? = nil,
        hasNewEpisodes: Bool? = nil,
        nextEpisodeAirDate: String? = nil,
        nextEpisodeCode: String? = nil
    ) {
        self.title = title
        self.service = service
        self.status = status
        self.watcher = watcher
        self.isStarred = isStarred
        self.progress = progress
        self.hasNewEpisodes = hasNewEpisodes
        self.nextEpisodeAirDate = nextEpisodeAirDate
        self.nextEpisodeCode = nextEpisodeCode
    }

    /// Status change. Adds `isStarred: false` when the show is starred and the new status is not
    /// star-eligible, because `/update-shows` otherwise silently drops the change (D2, `wouldClearStar`).
    public static func status(_ status: ShowStatus, for show: Show) -> ShowPatch {
        var patch = ShowPatch(title: show.title, service: show.service, status: status)
        if show.effectiveIsStarred && !status.isStarEligible {
            patch.isStarred = false
        }
        return patch
    }

    public static func watcher(_ watcher: Watcher, for show: Show) -> ShowPatch {
        ShowPatch(title: show.title, service: show.service, watcher: watcher)
    }

    public static func starred(_ isStarred: Bool, for show: Show) -> ShowPatch {
        ShowPatch(title: show.title, service: show.service, isStarred: isStarred)
    }

    /// Hand-set return date for a Waiting for Next Season show (yyyy-MM-dd), or nil to clear it. Clears the
    /// episode code too, matching the web `setReturnDate` mutation: a looked-up "S3 E1" may not match the new date.
    public static func returnDate(_ date: String?, for show: Show) -> ShowPatch {
        ShowPatch(title: show.title, service: show.service, nextEpisodeAirDate: date ?? "", nextEpisodeCode: "")
    }

    /// Which user-editable field this patch touches (used to coalesce the offline queue per `{id, field}`).
    public var field: Field {
        if status != nil { return .status }
        if watcher != nil { return .watcher }
        if isStarred != nil { return .star }
        if nextEpisodeAirDate != nil { return .returnDate }
        return .other
    }

    public enum Field: Hashable, Sendable { case status, watcher, star, returnDate, other }
}

/// Request body for `POST /update-shows`.
public struct ShowPatchRequest: Encodable, Sendable {
    public var patches: [ShowPatch]
    public init(patches: [ShowPatch]) { self.patches = patches }
}

/// Request body for `POST /delete-show`.
public struct DeleteShowRequest: Encodable, Sendable {
    public var title: String
    public var service: String
    public init(title: String, service: String) {
        self.title = title
        self.service = service
    }
}
