import CoreGraphics
import Foundation
import ImageIO

public enum ImageDecodingError: Error, Equatable, Sendable {
    case unreadable
    case emptyData
}

/// ImageIO thumbnail decoding. Runs on the global concurrent executor so the `ImageLoader` actor is
/// never blocked by a decode (`@concurrent`, SE-0461).
enum ImageDecoder {
    @concurrent
    static func decode(_ data: Data, maxPixelSize: Int?) async throws -> LoadedImage {
        try decodeSync(data, maxPixelSize: maxPixelSize)
    }

    static func decodeSync(_ data: Data, maxPixelSize: Int?) throws -> LoadedImage {
        guard !data.isEmpty else { throw ImageDecodingError.emptyData }
        let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, sourceOptions) else {
            throw ImageDecodingError.unreadable
        }
        var options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        if let maxPixelSize, maxPixelSize > 0 {
            options[kCGImageSourceThumbnailMaxPixelSize] = maxPixelSize
        }
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            throw ImageDecodingError.unreadable
        }
        return LoadedImage(cgImage: cgImage)
    }
}
