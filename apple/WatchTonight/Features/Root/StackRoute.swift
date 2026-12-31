import WatchTonightKit

/// What a tab's `NavigationStack` can push (persisted per window by `DestinationStack`): a show's detail
/// (macOS pushes; iOS/visionOS present it instead) or one of the Home trays' full lists.
nonisolated enum StackRoute: Hashable, Codable, Sendable {
    case show(ShowRef)
    case list(HomeList)
    /// The Done list, pushed from the bottom of iPhone Home (compact width has no Done tab since Movies, 2026-11-14).
    case done

    var showRef: ShowRef? {
        if case .show(let ref) = self { return ref }
        return nil
    }
}

/// The Home trays (iPhone), in display order. Each has a full-list screen reachable from its "›" header.
nonisolated enum HomeList: String, CaseIterable, Codable, Hashable, Sendable {
    case continueWatching
    case upNext
    case waitingForNextSeason

    var title: String {
        switch self {
        case .continueWatching: "Continue Watching"
        case .upNext: "Up Next"
        case .waitingForNextSeason: "Waiting for Next Season"
        }
    }

    /// The list tab whose detail sequence this tray pages through.
    var listTab: ListTab {
        switch self {
        case .continueWatching: .watching
        case .upNext, .waitingForNextSeason: .next
        }
    }

    /// The status the tray is "about"; rows in another status show a status caption in the full list.
    var primaryStatus: ShowStatus {
        switch self {
        case .continueWatching: .watching
        case .upNext: .upNext
        case .waitingForNextSeason: .waitingForNextSeason
        }
    }

    var emptyKind: EmptyState.Kind {
        switch self {
        case .continueWatching: .nothingWatching
        case .upNext, .waitingForNextSeason: .nothingQueued
        }
    }

    func shows(in lists: ShowLists) -> [Show] {
        switch self {
        case .continueWatching: lists.continueWatching
        case .upNext: lists.upNext
        case .waitingForNextSeason: lists.waitingForNextSeason
        }
    }
}
