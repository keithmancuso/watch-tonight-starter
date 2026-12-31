import SwiftUI
import WatchTonightKit

/// "New on YouTube" on Watching (2026-12-29, after the Frame TV app): the newest uploads from Alex's subscriptions
/// (`GET /youtube`), between Continue Watching and Up Next. Hidden until YouTube is signed in (sign-in happens on the
/// TV). A tap opens the video in the YouTube app.
struct YouTubeTray: View {
    let videos: [YouTubeVideo]

    @Environment(\.openURL) private var openURL
    @State private var launcher = DeepLinkLauncher()

    var body: some View {
        VStack(alignment: .leading, spacing: WTSpacing.md) {
            HStack(spacing: WTSpacing.xs) {
                Text("New on YouTube").font(.title2.bold())
                Spacer(minLength: 0)
            }
            .padding(.horizontal, WTSpacing.lg)

            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: WTSpacing.md) {
                    ForEach(videos) { video in
                        Button { open(video) } label: { YouTubeCard(video: video) }
                            .buttonStyle(CardButtonStyle())
                            .contextMenu {
                                Button("Open in YouTube", systemImage: "play.rectangle") { open(video) }
                                ShareLink(item: video.watchURL) { Label("Share", systemImage: "square.and.arrow.up") }
                            }
                            .containerRelativeFrame(.horizontal, count: ShowTray.widthDenominator, span: ShowTray.widthSpan, spacing: WTSpacing.md)
                            .accessibilityLabel(Text(verbatim: "\(video.title), \(video.channelTitle), \(video.agoLabel())"))
                            .accessibilityHint(Text("Opens YouTube"))
                    }
                }
                .scrollTargetLayout()
                .padding(.horizontal, WTSpacing.lg)
            }
            .scrollTargetBehavior(.viewAligned)
            .scrollIndicators(.hidden)
            .scrollClipDisabled()
        }
        .deepLinkFailureDialog(launcher)
    }

    private func open(_ video: YouTubeVideo) {
        Task { await launcher.open(DeepLinkResolver.youTubePlan(videoID: video.videoId), openURL: openURL) }
    }
}

private struct YouTubeCard: View {
    let video: YouTubeVideo

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Color.clear
                .aspectRatio(16 / 9, contentMode: .fit)
                .overlay {
                    RemoteImage(url: video.thumbnailURL, maxPixelSize: 800, contentMode: .fill) {
                        ArtworkPlaceholder()
                    }
                }
                .clipped()
            VStack(alignment: .leading, spacing: WTSpacing.xxs) {
                Text(verbatim: video.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Text(verbatim: "\(video.channelTitle) · \(video.agoLabel())")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .padding(.horizontal, WTSpacing.sm)
            .padding(.vertical, WTSpacing.sm)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(WTColor.card)
        .clipShape(RoundedRectangle(cornerRadius: WTRadius.card, style: .continuous))
    }
}
