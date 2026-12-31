import CoreGraphics
import Foundation

/// A decoded, downsampled bitmap ready for `Image(decorative:scale:)`.
///
/// `CGImage` is immutable once created, so sharing it across isolation domains is safe.
public struct LoadedImage: @unchecked Sendable {
    public let cgImage: CGImage
    public let pixelSize: CGSize

    public init(cgImage: CGImage) {
        self.cgImage = cgImage
        pixelSize = CGSize(width: cgImage.width, height: cgImage.height)
    }

    /// Approximate memory footprint, used as the memory-cache cost.
    public var byteCost: Int { cgImage.bytesPerRow * cgImage.height }

    /// Portrait posters get the blurred-fill treatment in `ShowArtwork`.
    public var isPortrait: Bool { pixelSize.height > pixelSize.width }
}
