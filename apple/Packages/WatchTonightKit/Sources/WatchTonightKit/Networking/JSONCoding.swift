import Foundation

enum JSONCoding {
    static func decoder() -> JSONDecoder {
        JSONDecoder()
    }

    /// Sorted keys so request bodies and snapshots are byte-stable (tests compare them).
    static func encoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return encoder
    }

    /// Pulls `{"error": "..."}` out of an error body; nil when absent or not JSON.
    static func errorMessage(from data: Data) -> String? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        if let message = object["error"] as? String, !message.isEmpty { return message }
        return nil
    }

    static func snippet(of data: Data, limit: Int = 200) -> String {
        let text = String(decoding: data.prefix(limit), as: UTF8.self)
        return data.count > limit ? text + "…" : text
    }
}
