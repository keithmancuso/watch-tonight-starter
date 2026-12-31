import Foundation

public enum Watcher: String, Codable, CaseIterable, Sendable, Identifiable {
    case together, alex, riley

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .together: "Together"
        case .alex: "Alex"
        case .riley: "Riley"
        }
    }

    public var systemImage: String {
        switch self {
        case .together: "person.2.fill"
        case .alex: "k.circle.fill"
        case .riley: "a.circle.fill"
        }
    }
}
