import Foundation
import SwiftUI

public enum StreamingService: Hashable, Sendable, Identifiable {
    case netflix, max, disney, peacock, paramount, prime, appletv, starz, recommendations
    case unknown(String)

    public init(rawID: String) {
        switch rawID {
        case "netflix": self = .netflix
        case "max": self = .max
        case "disney": self = .disney
        case "peacock": self = .peacock
        case "paramount": self = .paramount
        case "prime": self = .prime
        case "appletv": self = .appletv
        case "starz": self = .starz
        case "recommendations": self = .recommendations
        default: self = .unknown(rawID)
        }
    }

    public var id: String { rawID }

    public var rawID: String {
        switch self {
        case .netflix: "netflix"
        case .max: "max"
        case .disney: "disney"
        case .peacock: "peacock"
        case .paramount: "paramount"
        case .prime: "prime"
        case .appletv: "appletv"
        case .starz: "starz"
        case .recommendations: "recommendations"
        case .unknown(let raw): raw
        }
    }

    /// Web `SERVICE_META[...].name`; unknown ids are capitalized ("next" → "Next").
    public var displayName: String {
        switch self {
        case .netflix: "Netflix"
        case .max: "Max"
        case .disney: "Disney+"
        case .peacock: "Peacock"
        case .paramount: "Paramount+"
        case .prime: "Prime Video"
        case .appletv: "Apple TV+"
        case .starz: "Starz"
        case .recommendations: "Recommended"
        case .unknown(let raw): raw.capitalized
        }
    }

    public var color: Color { WTColor.service(self) }

    /// Name of the app that opens this service ("Open in Netflix").
    public var appName: String {
        switch self {
        case .netflix: "Netflix"
        case .max: "HBO Max"
        case .disney: "Disney+"
        case .peacock: "Peacock"
        case .paramount: "Paramount+"
        case .prime: "Prime Video"
        case .appletv: "Apple TV"
        case .starz: "STARZ"
        case .recommendations, .unknown: displayName
        }
    }

    /// App Store product page, used by `DeepLinkPlan.Fallback.appStore`.
    public var appStoreURL: URL? {
        let id: String? = switch self {
        case .netflix: "id363590051"
        case .max: "id971265422"
        case .disney: "id1446075923"
        case .peacock: "id1508186374"
        case .paramount: "id530168168"
        case .prime: "id545519333"
        case .appletv: "id1174078549"
        case .starz: "id422814614"
        case .recommendations, .unknown: nil
        }
        return id.flatMap { URL(string: "https://apps.apple.com/us/app/\($0)") }
    }

    /// Ordered for filters and legends (no `.unknown`).
    public static let known: [StreamingService] = [
        .netflix, .max, .disney, .peacock, .paramount, .prime, .appletv, .starz, .recommendations,
    ]
}
