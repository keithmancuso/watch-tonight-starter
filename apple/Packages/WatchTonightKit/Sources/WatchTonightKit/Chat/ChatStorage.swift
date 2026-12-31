import Foundation

/// Chat histories on disk: `<directory>/<key>.json`, newest 200 messages kept.
public actor ChatStorage {
    public static let messageCap = 200
    public nonisolated let directory: URL

    public init(directory: URL = FileLocations.chatDirectory) {
        self.directory = directory
    }

    public func load(_ key: String) async -> [UIMessage] {
        let url = fileURL(for: key)
        guard let data = try? Data(contentsOf: url) else { return [] }
        do {
            return try JSONCoding.decoder().decode([UIMessage].self, from: data)
        } catch {
            Log.chat.error("Chat history \(key, privacy: .public) unreadable, ignoring: \(String(describing: error), privacy: .public)")
            return []
        }
    }

    public func save(_ messages: [UIMessage], key: String) async {
        let capped = Array(messages.suffix(Self.messageCap))
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let data = try JSONCoding.encoder().encode(capped)
            try data.write(to: fileURL(for: key), options: .atomic)
        } catch {
            Log.chat.error("Chat history \(key, privacy: .public) not saved: \(String(describing: error), privacy: .public)")
        }
    }

    public func delete(_ key: String) async {
        try? FileManager.default.removeItem(at: fileURL(for: key))
    }

    public func deleteAll() async {
        guard let items = try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) else { return }
        for item in items where item.pathExtension == "json" {
            try? FileManager.default.removeItem(at: item)
        }
    }

    public nonisolated func fileURL(for key: String) -> URL {
        let safe = key.map { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" ? $0 : "_" }
        return directory.appending(path: String(safe) + ".json", directoryHint: .notDirectory)
    }
}
