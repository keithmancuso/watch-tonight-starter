import CoreTransferable
import Foundation
import UniformTypeIdentifiers

public extension UTType {
    static let watchTonightShowRef = UTType(exportedAs: "com.example.watchtonight.showref")
}

/// Stable identity for routes, windows, and drag & drop.
public struct ShowRef: Codable, Hashable, Sendable, Transferable {
    public var id: String
    public var service: String
    public var title: String

    public init(id: String, service: String, title: String) {
        self.id = id
        self.service = service
        self.title = title
    }

    /// Web app page for this show (default host; `AppRoute` produces the same path).
    public var webURL: URL {
        var components = URLComponents()
        components.scheme = "https"
        components.host = "tv.example.com"
        components.path = "/show/\(service)/\(title)"   // URLComponents percent-encodes the path
        return components.url ?? URL(string: "https://tv.example.com/")!
    }

    public static var transferRepresentation: some TransferRepresentation {
        CodableRepresentation(contentType: .watchTonightShowRef)
        ProxyRepresentation(exporting: \.webURL)
    }
}
