import Foundation

/// Decodes one array element, swallowing (and logging) failures so a single bad row never blanks the app.
public struct LenientElement<Value: Decodable & Sendable>: Decodable, Sendable {
    public let value: Value?
    public let error: String?

    public init(from decoder: any Decoder) throws {
        do {
            value = try Value(from: decoder)
            error = nil
        } catch {
            value = nil
            self.error = String(describing: error)
            Log.decoding.error("Skipping malformed \(String(describing: Value.self), privacy: .public) row: \(String(describing: error), privacy: .public)")
        }
    }
}

public enum LenientArray {
    /// Decodes `[Value]` from `data`, dropping elements that fail to decode. When the array is non-empty
    /// and EVERY element fails, throws `APIError.decoding` instead of returning `[]` (a schema break must
    /// not blank the app or overwrite the snapshot with nothing).
    public static func decode<Value: Decodable & Sendable>(_ type: Value.Type, from data: Data, decoder: JSONDecoder? = nil) throws -> [Value] {
        let elements = try (decoder ?? JSONCoding.decoder()).decode([LenientElement<Value>].self, from: data)
        let values = elements.compactMap(\.value)
        let skipped = elements.count - values.count
        if values.isEmpty && skipped > 0 {
            throw APIError.decoding(
                description: "All \(skipped) \(String(describing: Value.self)) rows failed to decode: \(elements.first?.error ?? "")",
                snippet: JSONCoding.snippet(of: data)
            )
        }
        return values
    }
}
