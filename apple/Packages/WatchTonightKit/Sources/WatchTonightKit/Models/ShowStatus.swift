import Foundation

public enum ShowStatus: String, Codable, CaseIterable, Sendable, Identifiable {
    case watching
    case upNext = "up_next"
    case waitingForNextEpisode = "waiting_for_next_episode"
    case completed
    case waitingForNextSeason = "waiting_for_next_season"
    case abandoned
    case notInterested = "not_interested"
    case recommended

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .watching: "Watching"
        case .upNext: "Up Next"
        case .waitingForNextEpisode: "Waiting for Next Episode"
        case .completed: "Completed"
        case .waitingForNextSeason: "Waiting for Next Season"
        case .abandoned: "Abandoned"
        case .notInterested: "Not Interested"
        case .recommended: "Recommended"
        }
    }

    public var systemImage: String {
        switch self {
        case .watching: "play.circle"
        case .upNext: "text.badge.plus"
        case .waitingForNextEpisode: "hourglass"
        case .completed: "checkmark.circle"
        case .waitingForNextSeason: "clock"
        case .abandoned: "hand.wave"
        case .notInterested: "nosign"
        case .recommended: "sparkles"
        }
    }

    /// Nothing watched yet — cards lead with critic scores instead of progress (web `QUEUED_STATUSES`).
    public var isQueued: Bool {
        switch self {
        case .upNext, .waitingForNextSeason, .recommended: true
        default: false
        }
    }

    /// Only these statuses may carry a star (mirrors `isStarEligible` in `convex/shows.ts`).
    public var isStarEligible: Bool {
        switch self {
        case .watching, .upNext, .waitingForNextEpisode: true
        default: false
        }
    }

    public var listTab: ListTab {
        switch self {
        case .recommended: .next     // no New tab any more; a suggestion is closest to the queue
        case .watching, .waitingForNextEpisode: .watching
        case .upNext, .waitingForNextSeason: .next
        case .completed, .abandoned, .notInterested: .done
        }
    }

    /// Order of the Move to / Add to list in every show menu (web `MENU_STATUSES` in ShowActions.tsx).
    /// `.recommended` is retired and only listed while a show still has it.
    public static let actionMenuOrder: [ShowStatus] = [
        .watching, .upNext, .waitingForNextEpisode, .waitingForNextSeason,
        .completed, .abandoned, .notInterested,
    ]

    /// Status names in show menus ("Completed (Already Watched)").
    public var menuName: String {
        switch self {
        case .completed: "Completed (Already Watched)"
        default: displayName
        }
    }

    /// Web `SHOW_STATUSES` order.
    public static let menuOrder: [ShowStatus] = [
        .watching, .upNext, .waitingForNextEpisode, .completed,
        .waitingForNextSeason, .abandoned, .notInterested, .recommended,
    ]
}
