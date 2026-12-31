import Foundation

/// `GET {webAppURL}/api/sports` — the next week of games with their national broadcasters and the services
/// that stream them. Mirrors `lib/sports.ts` on the web; keep the two in sync.
public struct SportsSchedule: Codable, Hashable, Sendable {
    public var generatedAt: String
    public var leagues: [SportsLeague]
    public var games: [SportsGame]

    public init(generatedAt: String, leagues: [SportsLeague], games: [SportsGame]) {
        self.generatedAt = generatedAt
        self.leagues = leagues
        self.games = games
    }

    enum CodingKeys: String, CodingKey { case generatedAt, leagues, games }

    /// One malformed game is dropped (and logged) instead of failing the whole schedule.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        generatedAt = try container.decodeIfPresent(String.self, forKey: .generatedAt) ?? ""
        leagues = try container.decodeIfPresent([SportsLeague].self, forKey: .leagues) ?? []
        games = try container.decodeIfPresent([LenientElement<SportsGame>].self, forKey: .games)?.compactMap(\.value) ?? []
    }

    public var generatedDate: Date? { SportsGame.parseDate(generatedAt) }

    /// Leagues that have at least one game, in the server's order.
    public var activeLeagues: [SportsLeague] {
        let present = Set(games.map(\.league))
        return leagues.filter { present.contains($0.id) }
    }
}

public struct SportsLeague: Codable, Hashable, Sendable, Identifiable {
    public var id: String          // "nba", "tennis"
    public var name: String        // "NBA", "Tennis"
    public var sport: String       // "basketball", "tennis"

    public init(id: String, name: String, sport: String) {
        self.id = id
        self.name = name
        self.sport = sport
    }
}

public struct SportsTeam: Codable, Hashable, Sendable {
    public var name: String             // "Indiana Pacers", "Carlos Alcaraz"
    public var shortName: String        // "Pacers", "C. Alcaraz"
    public var abbreviation: String     // "BAL"
    public var logo: String?            // team logo, or a tennis player's country flag
    public var rank: Int?               // college poll rank
    public var record: String?          // NBA "25-15" (2026-12-29)
    public var standing: Standing?      // NBA conference place

    public struct Standing: Codable, Hashable, Sendable {
        public var rank: Int
        public var conference: String   // "West"
        public init(rank: Int, conference: String) { self.rank = rank; self.conference = conference }
    }

    public init(name: String, shortName: String, abbreviation: String, logo: String? = nil, rank: Int? = nil,
                record: String? = nil, standing: Standing? = nil) {
        self.name = name
        self.shortName = shortName
        self.abbreviation = abbreviation
        self.logo = logo
        self.rank = rank
        self.record = record
        self.standing = standing
    }

    /// "25-15 · 3rd in West", or whichever half is known; empty for tennis players (same words as `teamStandingText`
    /// in `lib/sports.ts`, shown on every client).
    public var standingText: String {
        let place = standing.map { "\(Self.ordinal($0.rank)) in \($0.conference)" }
        return [record, place].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    static func ordinal(_ n: Int) -> String {
        let tens = n % 100
        let suffix = (11...13).contains(tens) ? "th" : (n % 10 == 1 ? "st" : n % 10 == 2 ? "nd" : n % 10 == 3 ? "rd" : "th")
        return "\(n)\(suffix)"
    }

    /// "#4 UConn" / "Ravens".
    public var displayName: String {
        rank.map { "#\($0) \(shortName)" } ?? shortName
    }

    public var logoURL: URL? { logo.flatMap(URLParsing.httpURL(from:)) }
}

public struct SportsWatchOption: Codable, Hashable, Sendable {
    public var service: String     // StreamingService raw id
    public var url: String         // service's sports page, or a web search for the game
    public var query: String?      // text to search for in the service's app

    public init(service: String, url: String, query: String? = nil) {
        self.service = service
        self.url = url
        self.query = query
    }

    public var streamingService: StreamingService { StreamingService(rawID: service) }
}

public struct SportsGame: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var league: String
    public var leagueName: String
    public var sport: String
    public var startTime: String           // ISO 8601
    public var timeTBD: Bool
    public var title: String               // "Knicks at Pacers", "C. Alcaraz vs F. Cobolli"
    public var away: SportsTeam?
    public var home: SportsTeam?
    public var note: String?               // "NBA Cup - Group Play", "Nitto ATP Finals · Group Stage"
    public var venue: String?
    public var broadcasts: [String]
    public var watch: [SportsWatchOption]
    public var isLive: Bool
    /// Over. The server keeps finished games for the rest of the evening (2026-12-03) so a night whose
    /// games already ended doesn't look empty.
    public var isFinal: Bool

    public init(
        id: String, league: String, leagueName: String, sport: String, startTime: String,
        timeTBD: Bool = false, title: String, away: SportsTeam? = nil, home: SportsTeam? = nil,
        note: String? = nil, venue: String? = nil, broadcasts: [String] = [], watch: [SportsWatchOption] = [],
        isLive: Bool = false, isFinal: Bool = false
    ) {
        self.id = id
        self.league = league
        self.leagueName = leagueName
        self.sport = sport
        self.startTime = startTime
        self.timeTBD = timeTBD
        self.title = title
        self.away = away
        self.home = home
        self.note = note
        self.venue = venue
        self.broadcasts = broadcasts
        self.watch = watch
        self.isLive = isLive
        self.isFinal = isFinal
    }

    enum CodingKeys: String, CodingKey {
        case id, league, leagueName, sport, startTime, timeTBD, title, away, home, note, venue, broadcasts, watch, isLive, isFinal
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        league = try c.decode(String.self, forKey: .league)
        leagueName = try c.decodeIfPresent(String.self, forKey: .leagueName) ?? league.uppercased()
        sport = try c.decodeIfPresent(String.self, forKey: .sport) ?? ""
        startTime = try c.decode(String.self, forKey: .startTime)
        guard Self.parseDate(startTime) != nil else {
            throw DecodingError.dataCorruptedError(forKey: .startTime, in: c, debugDescription: "Unparseable startTime \(startTime)")
        }
        timeTBD = try c.decodeIfPresent(Bool.self, forKey: .timeTBD) ?? false
        title = try c.decode(String.self, forKey: .title)
        away = try c.decodeIfPresent(SportsTeam.self, forKey: .away)
        home = try c.decodeIfPresent(SportsTeam.self, forKey: .home)
        note = try c.decodeIfPresent(String.self, forKey: .note)
        venue = try c.decodeIfPresent(String.self, forKey: .venue)
        broadcasts = try c.decodeIfPresent([String].self, forKey: .broadcasts) ?? []
        watch = try c.decodeIfPresent([SportsWatchOption].self, forKey: .watch) ?? []
        isLive = try c.decodeIfPresent(Bool.self, forKey: .isLive) ?? false
        isFinal = try c.decodeIfPresent(Bool.self, forKey: .isFinal) ?? false
    }

    /// Validated at decode time, so this only falls back for hand-built values.
    public var startDate: Date { Self.parseDate(startTime) ?? .distantFuture }

    /// Carried by a service Alex has.
    public var isStreamable: Bool { !watch.isEmpty }

    /// Same cut-off as the server: a game that started this long ago is over, whatever a cached copy says.
    public static let maxDuration: TimeInterval = 6 * 60 * 60

    /// Started more than `maxDuration` ago. The server drops these, but a schedule the app has held on to (an
    /// Apple TV left on the Sports tab for days) still lists them, so the views drop them too (2026-11-22).
    public func hasEnded(at now: Date) -> Bool {
        now.timeIntervalSince(startDate) > Self.maxDuration
    }

    /// Live per ESPN, or past its start time and still listed (the server drops finished games); never once
    /// `hasEnded`, so an old copy can't leave yesterday's games marked LIVE.
    public func isOnNow(at now: Date) -> Bool {
        guard !isFinal, !hasEnded(at: now) else { return false }
        return isLive || (!timeTBD && startDate <= now)
    }

    /// Tennis and soccer read home first with "vs" ("C. Alcaraz vs F. Cobolli"; the server puts the first-listed
    /// player in `home`); everything else away first ("Knicks at Pacers").
    public var teamsInDisplayOrder: (first: SportsTeam, second: SportsTeam, separator: String)? {
        guard let away, let home else { return nil }
        return sport == "tennis" || sport == "soccer" ? (home, away, "vs") : (away, home, "at")
    }

    /// "Heat 20-12 · 3rd in East   Mavericks 19-11 · 6th in West", away team first; nil when neither team has one.
    public var standingsLine: String? {
        guard let teams = teamsInDisplayOrder else { return nil }
        let parts = [teams.first, teams.second].compactMap { team -> String? in
            let text = team.standingText
            return text.isEmpty ? nil : "\(team.shortName) \(text)"
        }
        return parts.isEmpty ? nil : parts.joined(separator: "   ")
    }

    /// "#14 Houston at Colorado" — ranks included, falling back to the server title.
    public var displayTitle: String {
        guard let teams = teamsInDisplayOrder else { return title }
        return "\(teams.first.displayName) \(teams.separator) \(teams.second.displayName)"
    }

    /// "NBA · NBA Cup - Group Play · Prime Video".
    public var detailLine: String {
        ([leagueName, note].compactMap { $0 } + [broadcasts.joined(separator: " · ")])
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
    }

    static func parseDate(_ string: String) -> Date? {
        if let date = try? Date(string, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)) { return date }
        return try? Date(string, strategy: Date.ISO8601FormatStyle())
    }
}

// MARK: - Tonight's game in the Home hero

extension SportsSchedule {
    /// A game on Alex's services takes the first Home hero slide this long before it starts.
    public static let heroLeadTime: TimeInterval = 90 * 60
    /// After its start time a game counts as on (the schedule can lag 15 minutes) until it is Final or this long passes.
    public static let heroOnFor: TimeInterval = 3 * 60 * 60

    /// The game for the Home hero: on one of Alex's services, live or starting within `heroLeadTime`. Live beats
    /// soon; otherwise the earliest start wins. Same as `screens.heroGame` in tizen/js/screens.js (suggestion #1,
    /// Alex, 2026-12-31).
    public func heroGame(now: Date) -> SportsGame? {
        games
            .filter { $0.isStreamable && !$0.isFinal && !$0.timeTBD && Self.isHeroCandidate($0, now: now) }
            .min { a, b in
                let aOn = Self.isHeroOn(a, now: now), bOn = Self.isHeroOn(b, now: now)
                if aOn != bOn { return aOn }
                return a.startDate < b.startDate
            }
    }

    /// Live, or past its start time by less than `heroOnFor`.
    public static func isHeroOn(_ game: SportsGame, now: Date) -> Bool {
        game.isLive || (game.startDate <= now && now.timeIntervalSince(game.startDate) < heroOnFor)
    }

    static func isHeroCandidate(_ game: SportsGame, now: Date) -> Bool {
        isHeroOn(game, now: now) || (game.startDate > now && game.startDate.timeIntervalSince(now) <= heroLeadTime)
    }
}
