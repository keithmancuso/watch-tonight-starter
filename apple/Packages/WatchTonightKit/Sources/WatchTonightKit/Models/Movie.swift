import Foundation

/// The Movies tab (`GET {apiBase}/movies`): recent movies sorted by the server into Worth Renting (a normal
/// Apple TV rental, ≤ $5.99), New on Your Services, and Still Premium (~$19.99 PVOD, or buy-only).
public struct MovieList: Codable, Hashable, Sendable {
    /// Last price check, ms since 1970 (nil before the first one).
    public var checkedAt: Double?
    public var syncStatus: String?
    public var syncError: String?
    public var fairRentMax: Double
    public var worthRenting: [Movie]
    public var streaming: [Movie]
    public var premium: [Movie]

    public init(checkedAt: Double? = nil, syncStatus: String? = nil, syncError: String? = nil, fairRentMax: Double = 5.99,
                worthRenting: [Movie] = [], streaming: [Movie] = [], premium: [Movie] = []) {
        self.checkedAt = checkedAt
        self.syncStatus = syncStatus
        self.syncError = syncError
        self.fairRentMax = fairRentMax
        self.worthRenting = worthRenting
        self.streaming = streaming
        self.premium = premium
    }

    enum CodingKeys: String, CodingKey {
        case checkedAt, syncStatus, syncError, fairRentMax, worthRenting, streaming, premium
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        checkedAt = try c.decodeIfPresent(Double.self, forKey: .checkedAt)
        syncStatus = try c.decodeIfPresent(String.self, forKey: .syncStatus)
        syncError = try c.decodeIfPresent(String.self, forKey: .syncError)
        fairRentMax = try c.decodeIfPresent(Double.self, forKey: .fairRentMax) ?? 5.99
        func lenient(_ key: CodingKeys) throws -> [Movie] {
            (try c.decodeIfPresent([LenientElement<Movie>].self, forKey: key) ?? []).compactMap(\.value)
        }
        worthRenting = try lenient(.worthRenting)
        streaming = try lenient(.streaming)
        premium = try lenient(.premium)
    }

    public var checkedDate: Date? { checkedAt.map { Date(timeIntervalSince1970: $0 / 1000) } }
    public var isEmpty: Bool { worthRenting.isEmpty && streaming.isEmpty && premium.isEmpty }

    /// Drops a movie from every section (after "Not for me").
    public func removing(_ jwId: String) -> MovieList {
        var copy = self
        copy.worthRenting.removeAll { $0.jwId == jwId }
        copy.streaming.removeAll { $0.jwId == jwId }
        copy.premium.removeAll { $0.jwId == jwId }
        return copy
    }
}

public struct Movie: Codable, Hashable, Sendable, Identifiable {
    public enum PriceState: String, Codable, Sendable {
        case fair, dropping, premium
        case buyOnly = "buy_only"
        case none

        public init(from decoder: any Decoder) throws {
            self = PriceState(rawValue: try decoder.singleValueContainer().decode(String.self)) ?? .none
        }
    }

    public var jwId: String
    public var title: String
    public var year: Int?
    public var releaseDate: String?
    public var runtime: Int?
    public var synopsis: String?
    public var posterUrl: String?
    public var backdropUrl: String?
    public var imdbScore: Double?
    public var rottenTomatoesScore: Int?
    public var appleUrl: String?
    public var rentPrice: Double?
    public var buyPrice: Double?
    public var priceState: PriceState
    /// The premium price we saw before it fell to a fair rental.
    public var droppedFrom: Double?
    /// When it reached a fair price, ms since 1970.
    public var fairSince: Double?
    /// SERVICE_META id of one of Alex's services carrying it, its link, and the arrival date (YYYY-MM-DD).
    public var streamingService: String?
    public var streamingUrl: String?
    public var streamingSince: String?

    public init(jwId: String, title: String, year: Int? = nil, releaseDate: String? = nil, runtime: Int? = nil,
                synopsis: String? = nil, posterUrl: String? = nil, backdropUrl: String? = nil, imdbScore: Double? = nil,
                rottenTomatoesScore: Int? = nil, appleUrl: String? = nil, rentPrice: Double? = nil, buyPrice: Double? = nil,
                priceState: PriceState = .none, droppedFrom: Double? = nil, fairSince: Double? = nil,
                streamingService: String? = nil, streamingUrl: String? = nil, streamingSince: String? = nil) {
        self.jwId = jwId
        self.title = title
        self.year = year
        self.releaseDate = releaseDate
        self.runtime = runtime
        self.synopsis = synopsis
        self.posterUrl = posterUrl
        self.backdropUrl = backdropUrl
        self.imdbScore = imdbScore
        self.rottenTomatoesScore = rottenTomatoesScore
        self.appleUrl = appleUrl
        self.rentPrice = rentPrice
        self.buyPrice = buyPrice
        self.priceState = priceState
        self.droppedFrom = droppedFrom
        self.fairSince = fairSince
        self.streamingService = streamingService
        self.streamingUrl = streamingUrl
        self.streamingSince = streamingSince
    }

    enum CodingKeys: String, CodingKey {
        case jwId, title, year, releaseDate, runtime, synopsis, posterUrl, backdropUrl, imdbScore, rottenTomatoesScore
        case appleUrl, rentPrice, buyPrice, priceState, droppedFrom, fairSince, streamingService, streamingUrl, streamingSince
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        jwId = try c.decode(String.self, forKey: .jwId)
        title = try c.decode(String.self, forKey: .title)
        year = try c.decodeIfPresent(Int.self, forKey: .year)
        releaseDate = try c.decodeIfPresent(String.self, forKey: .releaseDate)
        runtime = try c.decodeIfPresent(Int.self, forKey: .runtime)
        synopsis = try c.decodeIfPresent(String.self, forKey: .synopsis)
        posterUrl = try c.decodeIfPresent(String.self, forKey: .posterUrl)
        backdropUrl = try c.decodeIfPresent(String.self, forKey: .backdropUrl)
        imdbScore = try c.decodeIfPresent(Double.self, forKey: .imdbScore)
        rottenTomatoesScore = (try? c.decodeIfPresent(Double.self, forKey: .rottenTomatoesScore)).flatMap { $0 }.map { Int($0.rounded()) }
        appleUrl = try c.decodeIfPresent(String.self, forKey: .appleUrl)
        rentPrice = try c.decodeIfPresent(Double.self, forKey: .rentPrice)
        buyPrice = try c.decodeIfPresent(Double.self, forKey: .buyPrice)
        priceState = try c.decodeIfPresent(PriceState.self, forKey: .priceState) ?? .none
        droppedFrom = try c.decodeIfPresent(Double.self, forKey: .droppedFrom)
        fairSince = try c.decodeIfPresent(Double.self, forKey: .fairSince)
        streamingService = try c.decodeIfPresent(String.self, forKey: .streamingService)
        streamingUrl = try c.decodeIfPresent(String.self, forKey: .streamingUrl)
        streamingSince = try c.decodeIfPresent(String.self, forKey: .streamingSince)
    }

    public var id: String { jwId }
    public var posterURL: URL? { posterUrl.flatMap(URLParsing.httpURL(from:)) }
    public var backdropURL: URL? { backdropUrl.flatMap(URLParsing.httpURL(from:)) }
    public var service: StreamingService? { streamingService.map { StreamingService(rawID: $0) } }

    /// "2026 · 1h 47m · 🍅 95%".
    public var metaLine: String {
        var parts: [String] = []
        if let year { parts.append(String(year)) }
        if let runtime, runtime > 0 { parts.append("\(runtime / 60)h \(runtime % 60)m") }
        if let rottenTomatoesScore { parts.append("🍅 \(rottenTomatoesScore)%") }
        else if let imdbScore { parts.append(String(format: "IMDb %.1f", imdbScore)) }
        return parts.joined(separator: " · ")
    }

    /// "$5.99".
    public static func price(_ value: Double) -> String { String(format: "$%.2f", value) }

    /// "Rent $5.99", "Rent $19.99", "Buy only · $24.99".
    public var priceLabel: String? {
        switch priceState {
        case .fair, .dropping, .premium: rentPrice.map { "Rent \(Self.price($0))" }
        case .buyOnly: buyPrice.map { "Buy only · \(Self.price($0))" }
        case .none: nil
        }
    }

    /// "was $19.99" when we saw the drop happen.
    public var wasLabel: String? { droppedFrom.map { "was \(Self.price($0))" } }

    public var fairSinceDate: Date? { fairSince.map { Date(timeIntervalSince1970: $0 / 1000) } }

    /// The arrival day on Alex's service, at local midnight.
    public var streamingSinceDate: Date? {
        guard let parts = streamingSince?.split(separator: "-").compactMap({ Int($0) }), parts.count == 3 else { return nil }
        return Calendar.current.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }

    /// Stand-in shows for the deep-link resolver (never stored): the Apple TV store page, or the service carrying it.
    public var appleTVStandIn: Show {
        Show(id: "movie-\(jwId)", creationTime: 0, title: title, service: StreamingService.appletv.rawID,
             thumbnailUrl: posterUrl ?? "", appUrl: appleUrl)
    }

    public var streamingStandIn: Show? {
        guard let streamingService else { return nil }
        return Show(id: "movie-\(jwId)-\(streamingService)", creationTime: 0, title: title, service: streamingService,
                    thumbnailUrl: posterUrl ?? "", appUrl: streamingUrl)
    }
}
