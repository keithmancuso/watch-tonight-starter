import Foundation

/// Last successful `/shows` payload, persisted as JSON so cold starts render instantly.
public actor SnapshotCache {
    public struct Snapshot: Codable, Sendable, Equatable {
        public var shows: [Show]
        public var serviceMeta: [ServiceMetaRecord]
        public var savedAt: Date
        public var baseURL: String
        public var version: Int

        public init(shows: [Show], serviceMeta: [ServiceMetaRecord], savedAt: Date, baseURL: String, version: Int = SnapshotCache.version) {
            self.shows = shows
            self.serviceMeta = serviceMeta
            self.savedAt = savedAt
            self.baseURL = baseURL
            self.version = version
        }
    }

    public static let version = 1
    public nonisolated let fileURL: URL

    public init(directory: URL = FileLocations.cacheDirectory) {
        fileURL = directory.appending(path: "snapshot-v\(Self.version).json", directoryHint: .notDirectory)
    }

    /// Returns nil when missing, unreadable, from another base URL, or a different format version.
    public func load(baseURL: String) async -> Snapshot? {
        guard let data = try? Data(contentsOf: fileURL) else { return nil }
        do {
            let snapshot = try JSONCoding.decoder().decode(Snapshot.self, from: data)
            guard snapshot.version == Self.version, snapshot.baseURL == baseURL else { return nil }
            return snapshot
        } catch {
            Log.cache.error("Snapshot unreadable, ignoring: \(String(describing: error), privacy: .public)")
            return nil
        }
    }

    public func save(_ snapshot: Snapshot) async {
        do {
            FileLocations.ensure(fileURL.deletingLastPathComponent())
            let data = try JSONCoding.encoder().encode(snapshot)
            try data.write(to: fileURL, options: .atomic)
        } catch {
            Log.cache.error("Snapshot save failed: \(String(describing: error), privacy: .public)")
        }
    }

    public func clear() async {
        try? FileManager.default.removeItem(at: fileURL)
    }
}
