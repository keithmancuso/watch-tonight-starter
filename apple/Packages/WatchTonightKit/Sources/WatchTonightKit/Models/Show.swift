import Foundation

/// One row of the Convex `shows` table as served by `GET /shows`.
///
/// `status` and `watcher` are kept as raw strings so unknown server values survive a decode → encode
/// round-trip (and the cached snapshot) instead of being silently dropped.
public struct Show: Codable, Hashable, Identifiable, Sendable {
    public var id: String                 // "_id"
    public var creationTime: Double       // "_creationTime" (ms since epoch, fractional)
    public var title: String
    public var service: String            // raw id; see StreamingService
    public var thumbnailUrl: String       // may be ""
    public var progress: String
    public var hasNewEpisodes: Bool
    public var statusRaw: String?         // "status"
    public var watcherRaw: String?        // "watcher"
    public var trailerUrl: String?
    public var appUrl: String?
    public var sortOrder: Double?
    public var statusChangedAt: Double?
    public var lastProgressAt: Double?
    public var nextEpisodeAirDate: String?  // yyyy-MM-dd
    public var nextEpisodeCode: String?     // "S2 E6"
    public var isStarred: Bool?
    public var starredAt: Double?
    public var rottenTomatoesScore: Double?  // 0–100 Tomatometer
    public var metacriticScore: Double?      // 0–100 Metascore
    public var ratingsCheckedAt: Double?     // ms; set even when no score was found

    public init(
        id: String,
        creationTime: Double,
        title: String,
        service: String,
        thumbnailUrl: String = "",
        progress: String = "",
        hasNewEpisodes: Bool = false,
        statusRaw: String? = nil,
        watcherRaw: String? = nil,
        trailerUrl: String? = nil,
        appUrl: String? = nil,
        sortOrder: Double? = nil,
        statusChangedAt: Double? = nil,
        lastProgressAt: Double? = nil,
        nextEpisodeAirDate: String? = nil,
        nextEpisodeCode: String? = nil,
        isStarred: Bool? = nil,
        starredAt: Double? = nil,
        rottenTomatoesScore: Double? = nil,
        metacriticScore: Double? = nil,
        ratingsCheckedAt: Double? = nil
    ) {
        self.id = id
        self.creationTime = creationTime
        self.title = title
        self.service = service
        self.thumbnailUrl = thumbnailUrl
        self.progress = progress
        self.hasNewEpisodes = hasNewEpisodes
        self.statusRaw = statusRaw
        self.watcherRaw = watcherRaw
        self.trailerUrl = trailerUrl
        self.appUrl = appUrl
        self.sortOrder = sortOrder
        self.statusChangedAt = statusChangedAt
        self.lastProgressAt = lastProgressAt
        self.nextEpisodeAirDate = nextEpisodeAirDate
        self.nextEpisodeCode = nextEpisodeCode
        self.isStarred = isStarred
        self.starredAt = starredAt
        self.rottenTomatoesScore = rottenTomatoesScore
        self.metacriticScore = metacriticScore
        self.ratingsCheckedAt = ratingsCheckedAt
    }

    enum CodingKeys: String, CodingKey {
        case id = "_id"
        case creationTime = "_creationTime"
        case title, service, thumbnailUrl, progress, hasNewEpisodes
        case statusRaw = "status"
        case watcherRaw = "watcher"
        case trailerUrl, appUrl, sortOrder, statusChangedAt, lastProgressAt
        case nextEpisodeAirDate, nextEpisodeCode, isStarred, starredAt
        case rottenTomatoesScore, metacriticScore, ratingsCheckedAt
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        creationTime = try c.decode(Double.self, forKey: .creationTime)
        title = try c.decode(String.self, forKey: .title)
        service = try c.decode(String.self, forKey: .service)
        thumbnailUrl = try c.decodeIfPresent(String.self, forKey: .thumbnailUrl) ?? ""
        progress = try c.decodeIfPresent(String.self, forKey: .progress) ?? ""
        hasNewEpisodes = try c.decodeIfPresent(Bool.self, forKey: .hasNewEpisodes) ?? false
        statusRaw = try c.decodeIfPresent(String.self, forKey: .statusRaw)
        watcherRaw = try c.decodeIfPresent(String.self, forKey: .watcherRaw)
        trailerUrl = try c.decodeIfPresent(String.self, forKey: .trailerUrl)
        appUrl = try c.decodeIfPresent(String.self, forKey: .appUrl)
        sortOrder = try c.decodeIfPresent(Double.self, forKey: .sortOrder)
        statusChangedAt = try c.decodeIfPresent(Double.self, forKey: .statusChangedAt)
        lastProgressAt = try c.decodeIfPresent(Double.self, forKey: .lastProgressAt)
        nextEpisodeAirDate = try c.decodeIfPresent(String.self, forKey: .nextEpisodeAirDate)
        nextEpisodeCode = try c.decodeIfPresent(String.self, forKey: .nextEpisodeCode)
        isStarred = try c.decodeIfPresent(Bool.self, forKey: .isStarred)
        starredAt = try c.decodeIfPresent(Double.self, forKey: .starredAt)
        rottenTomatoesScore = try c.decodeIfPresent(Double.self, forKey: .rottenTomatoesScore)
        metacriticScore = try c.decodeIfPresent(Double.self, forKey: .metacriticScore)
        ratingsCheckedAt = try c.decodeIfPresent(Double.self, forKey: .ratingsCheckedAt)
    }
}
