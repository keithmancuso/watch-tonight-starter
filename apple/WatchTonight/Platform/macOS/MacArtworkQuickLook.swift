import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers
import WatchTonightKit

/// Space in the grid: writes the cached artwork to a PNG in the container's temporary directory so the system
/// Quick Look panel can show it (UI-SPEC §8 — "real Quick Look of the cached artwork file").
enum MacArtworkQuickLook {
    static func fileURL(for show: Show) async -> URL? {
        guard let url = show.thumbnailURL else { return nil }
        guard let image = try? await ImageLoader.shared.image(for: url, maxPixelSize: nil) else { return nil }
        let directory = FileManager.default.temporaryDirectory.appending(path: "QuickLook", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = directory.appending(path: "\(fileName(for: show.title)).png")
        return write(image.cgImage, to: file) ? file : nil
    }

    /// "The Bear" → "The Bear"; path separators and control characters are stripped.
    static func fileName(for title: String) -> String {
        let cleaned = title.unicodeScalars.filter { !CharacterSet(charactersIn: "/:\\").contains($0) && !CharacterSet.controlCharacters.contains($0) }
        let name = String(String.UnicodeScalarView(cleaned)).trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? "Artwork" : name
    }

    private static func write(_ image: CGImage, to url: URL) -> Bool {
        guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
            return false
        }
        CGImageDestinationAddImage(destination, image, nil)
        return CGImageDestinationFinalize(destination)
    }
}
