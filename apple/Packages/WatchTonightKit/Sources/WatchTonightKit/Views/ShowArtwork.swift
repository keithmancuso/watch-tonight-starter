import SwiftUI

/// 16:9 artwork for a show. Landscape images fill; portrait posters sit on a blurred copy of
/// themselves; missing/failed artwork shows `wt.muted` + a `tv` symbol. Decorative (hidden from VoiceOver).
public struct ShowArtwork: View {
    private let show: Show
    private let maxPixelSize: Int?
    private let cornerRadius: CGFloat

    public init(show: Show, maxPixelSize: Int?, cornerRadius: CGFloat) {
        self.show = show
        self.maxPixelSize = maxPixelSize
        self.cornerRadius = cornerRadius
    }

    public var body: some View {
        Color.clear
            .aspectRatio(16 / 9, contentMode: .fit)
            .overlay {
                RemoteImageContent(url: show.thumbnailURL, maxPixelSize: maxPixelSize) { image in
                    artwork(image)
                } placeholder: {
                    ArtworkPlaceholder()
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private func artwork(_ image: LoadedImage) -> some View {
        let base = Image(decorative: image.cgImage, scale: 1).resizable()
        if image.isPortrait {
            ZStack {
                base.aspectRatio(contentMode: .fill)
                    .blur(radius: 24, opaque: true)
                    .overlay(Color.black.opacity(0.25))
                base.aspectRatio(contentMode: .fit)
                    .shadow(color: .black.opacity(0.35), radius: 8, y: 2)
            }
            .clipped()
        } else {
            Color.clear
                .overlay { base.aspectRatio(contentMode: .fill) }
                .clipped()
        }
    }
}

/// `wt.muted` fill with a `tv` symbol — also used by the 29 empty-thumbnail rows.
public struct ArtworkPlaceholder: View {
    public init() {}

    public var body: some View {
        WTColor.muted
            .overlay {
                Image(systemName: "tv")
                    .font(.title2)
                    .foregroundStyle(.secondary)
            }
    }
}
