import SwiftUI

/// Artwork view over `ImageLoader` (§3.8). Renders `Image(decorative:scale:)` — callers add the
/// accessibility label on the composite element.
public struct RemoteImage<Placeholder: View>: View {
    private let url: URL?
    private let maxPixelSize: Int?
    private let contentMode: ContentMode
    private let placeholder: () -> Placeholder

    public init(
        url: URL?,
        maxPixelSize: Int?,
        contentMode: ContentMode = .fill,
        @ViewBuilder placeholder: @escaping () -> Placeholder
    ) {
        self.url = url
        self.maxPixelSize = maxPixelSize
        self.contentMode = contentMode
        self.placeholder = placeholder
    }

    public var body: some View {
        RemoteImageContent(url: url, maxPixelSize: maxPixelSize) { image in
            Self.render(image, contentMode: contentMode)
        } placeholder: {
            placeholder()
        }
    }

    @ViewBuilder
    static func render(_ image: LoadedImage, contentMode: ContentMode) -> some View {
        let view = Image(decorative: image.cgImage, scale: 1).resizable()
        switch contentMode {
        case .fill:
            Color.clear
                .overlay { view.aspectRatio(contentMode: .fill) }
                .clipped()
        case .fit:
            view.aspectRatio(contentMode: .fit)
        }
    }
}
