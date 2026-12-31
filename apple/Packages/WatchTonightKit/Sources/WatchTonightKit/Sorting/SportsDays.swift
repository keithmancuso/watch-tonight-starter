import Foundation

/// Which games the Sports tab shows.
public enum SportsFilter: String, CaseIterable, Codable, Hashable, Sendable, Identifiable {
    /// Every game, with streamable ones highlighted.
    case all
    /// Only games on one of Alex's services.
    case streamable

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .all: "All Games"
        case .streamable: "On My Services"
        }
    }
}

/// One day's games, soonest first. Games already under way are listed under today.
public struct SportsDay: Hashable, Sendable, Identifiable {
    public var id: Date { day }
    /// Start of the local calendar day.
    public var day: Date
    /// "Today", "Tomorrow", "Saturday, Nov 15".
    public var title: String
    public var games: [SportsGame]
}

public extension SportsSchedule {
    /// `league == nil` means every league. With `now`, games that have already ended are left out.
    func games(filter: SportsFilter, league: String?, now: Date? = nil) -> [SportsGame] {
        games.filter { game in
            (league == nil || game.league == league) && (filter == .all || game.isStreamable)
                && !(now.map(game.hasEnded(at:)) ?? false)
        }
    }

    func days(filter: SportsFilter, league: String?, now: Date, calendar: Calendar = .current, locale: Locale = .current) -> [SportsDay] {
        let today = calendar.startOfDay(for: now)
        var days: [SportsDay] = []
        let sorted = games(filter: filter, league: league, now: now).sorted { lhs, rhs in
            lhs.startDate != rhs.startDate ? lhs.startDate < rhs.startDate : lhs.title < rhs.title
        }
        for game in sorted {
            let day = max(calendar.startOfDay(for: game.startDate), today)
            if days.last?.day == day {
                days[days.count - 1].games.append(game)
            } else {
                days.append(SportsDay(day: day, title: Self.dayTitle(day, today: today, calendar: calendar, locale: locale), games: [game]))
            }
        }
        return days
    }

    /// Games today (including ones under way or just finished) that aren't on Alex's services: what
    /// "On My Services" hides, so the screen can say so instead of looking like a night without games.
    func otherChannelsToday(league: String?, now: Date, calendar: Calendar = .current) -> Int {
        games(filter: .all, league: league, now: now).filter { game in
            !game.isStreamable && calendar.isDate(max(game.startDate, now), inSameDayAs: now)
        }.count
    }

    static func dayTitle(_ day: Date, today: Date, calendar: Calendar, locale: Locale) -> String {
        let offset = calendar.dateComponents([.day], from: today, to: day).day ?? 0
        switch offset {
        case ...0: return "Today"
        case 1: return "Tomorrow"
        default:
            let style = Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone)
            return day.formatted(style.weekday(.wide).month(.abbreviated).day())
        }
    }
}
