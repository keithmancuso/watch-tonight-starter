import SwiftUI
import WatchTonightKit
import WebKit

/// Trailer (UI-SPEC §6.5 item 3): blurred poster + 56 pt glass play button that swaps in the inline YouTube embed
/// (`WebView` over a `WebPage`), plus an "Open in YouTube" link. Non-YouTube trailers → bordered `Link`.
/// SPEC-DEVIATION: the Mac collapsed `DisclosureGroup` is omitted (no `AppSettings` key exists for it).
struct TrailerPlayerView: View {
    let show: Show

    @Environment(AppSettings.self) private var settings
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isPlaying = false
    @State private var page: WebPage?

    private var trailerURL: URL? { show.trailerUrl.flatMap { URLParsing.httpURL(from: $0) } }
    private var videoID: String? { show.trailerUrl.flatMap(TrailerLink.videoID(from:)) }

    var body: some View {
        if let videoID {
            VStack(alignment: .leading, spacing: WTSpacing.sm) {
                if settings.trailersInline {
                    player(videoID: videoID)
                        .aspectRatio(16 / 9, contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: WTRadius.hero, style: .continuous))
                        .animation(WTMotion.resolved(WTMotion.fade, reduceMotion: reduceMotion), value: isPlaying)
                }
                if settings.trailersInline {
                    Link(destination: TrailerLink.watchURL(id: videoID)) {
                        Label("Open in YouTube", systemImage: "play.rectangle.fill")
                    }
                    .font(.subheadline)
                    .buttonStyle(.borderless)
                    .wtLinkPointer()
                } else {
                    Link(destination: TrailerLink.watchURL(id: videoID)) {
                        Label("Watch Trailer on YouTube", systemImage: "play.rectangle.fill")
                    }
                    .buttonStyle(.bordered)
                    .wtLinkPointer()
                }
            }
        } else if let trailerURL {
            Link(destination: trailerURL) {
                Label("Watch Trailer", systemImage: "play.rectangle.fill")
            }
            .buttonStyle(.bordered)
            .wtLinkPointer()
        }
    }

    @ViewBuilder
    private func player(videoID: String) -> some View {
        if isPlaying, let page {
            WebView(page)
                .webViewLinkPreviews(.disabled)
                .webViewBackForwardNavigationGestures(.disabled)
                .accessibilityLabel(Text("Trailer video"))
        } else {
            ZStack {
                ShowArtwork(show: show, maxPixelSize: 640, cornerRadius: 0)
                    .blur(radius: 12)
                    .overlay(Color.black.opacity(0.35))
                Button {
                    let page = DetailTrailerPage.make()
                    _ = page.load(html: TrailerLink.embedHTML(id: videoID), baseURL: TrailerLink.embedPageBaseURL)
                    self.page = page
                    isPlaying = true
                } label: {
                    Image(systemName: "play.fill")
                        .font(.title2.weight(.semibold))
                        .frame(width: 56, height: 56)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .wtGlass(in: Circle())
                .environment(\.colorScheme, .dark)
                .accessibilityLabel(Text("Play trailer"))
                .accessibilityHint(Text("Plays the trailer for \(show.title) inline"))
            }
        }
    }
}
