import Foundation

/// One row of `service_meta` (`GET /service-meta`). Advisory only — see ARCHITECTURE D5.
public struct ServiceMetaRecord: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var creationTime: Double
    public var service: String
    public var lastScraped: String
    public var status: String
    public var error: String?

    public init(id: String, creationTime: Double, service: String, lastScraped: String, status: String, error: String? = nil) {
        self.id = id
        self.creationTime = creationTime
        self.service = service
        self.lastScraped = lastScraped
        self.status = status
        self.error = error
    }

    enum CodingKeys: String, CodingKey {
        case id = "_id"
        case creationTime = "_creationTime"
        case service, lastScraped, status, error
    }

    /// Parses both `2026-03-30T21:24:16.000Z` and `2026-03-30T04:43:10Z`.
    public var lastScrapedDate: Date? {
        let fractional = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
        if let date = try? fractional.parse(lastScraped) { return date }
        return try? Date.ISO8601FormatStyle().parse(lastScraped)
    }

    public var isError: Bool { status == "error" }

    public var streamingService: StreamingService { StreamingService(rawID: service) }
}
