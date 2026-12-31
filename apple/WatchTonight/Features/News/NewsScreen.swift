import AVKit
import SwiftUI
import WatchTonightKit

/// News tab (added 2026-11-22): one narrated, animated video a day about the Daily Top Story, written and voiced
/// by Claude from the day's reporting (sources listed under the player and on the video's end card). Data comes
/// from Convex `GET /news`; the MP4 carries an English subtitle track the system player can turn on.
struct NewsScreen: View {
    @Environment(NewsStore.self) private var news

    var body: some View {
        content
            .navigationTitle(AppTab.news.title)
            .modifier(LibraryTitleMode())
            #if os(macOS)
            .toolbar {
                ToolbarItem {
                    Button("Refresh", systemImage: "arrow.clockwise") { Task { await news.load() } }
                        .help(Text("Refresh the news"))
                }
            }
            #endif
            .task { await news.loadIfNeeded() }
            .refreshable { await news.load() }
    }

    @ViewBuilder
    private var content: some View {
        switch news.phase {
        case .idle, .loading:
            ProgressView("Loading today’s story…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .failed(let message):
            EmptyState(kind: .error(message: message), primary: { Task { await news.load() } })
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .loaded:
            if let video = news.current {
                NewsPage(video: video)
            } else {
                ContentUnavailableView {
                    Label("No story yet", systemImage: "newspaper")
                } description: {
                    Text("Today’s story lands every morning.")
                } actions: {
                    Button("Check again") { Task { await news.load() } }
                }
            }
        }
    }
}

private struct NewsPage: View {
    let video: NewsVideo
    @Environment(NewsStore.self) private var news
    @Environment(\.openURL) private var openURL

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: WTSpacing.xxl) {
                NewsPlayer(video: video)
                    .frame(maxWidth: 1200)

                VStack(alignment: .leading, spacing: WTSpacing.sm) {
                    Text("The Top Story · \(video.longDateLabel) · \(video.durationLabel)")
                        .font(.caption.monospaced().weight(.semibold))
                        .textCase(.uppercase)
                        .foregroundStyle(.orange)
                    Text(video.title)
                        .font(.system(.largeTitle, design: .serif).weight(.bold))
                    Text(video.summary)
                        .font(.body)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if !video.sources.isEmpty {
                        sources
                    }
                    Text("Written, animated and narrated by Claude from the day’s Top Story. Synthetic voice.")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
                .frame(maxWidth: 900, alignment: .leading)

                if news.videos.count > 1 {
                    earlier
                }
            }
            .padding(WTSpacing.xl)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var sources: some View {
        VStack(alignment: .leading, spacing: WTSpacing.xs) {
            Text("Sources").font(.subheadline.weight(.semibold))
            ForEach(video.sources, id: \.name) { source in
                if let url = source.url.flatMap(URL.init(string:)) {
                    Button {
                        openURL(url)
                    } label: {
                        Label(source.name, systemImage: "arrow.up.right.square")
                    }
                    .buttonStyle(.borderless)
                    .font(.subheadline)
                } else {
                    Text(source.name).font(.subheadline).foregroundStyle(.secondary)
                }
            }
        }
        .padding(.top, WTSpacing.xs)
    }

    private var earlier: some View {
        VStack(alignment: .leading, spacing: WTSpacing.md) {
            Text("Earlier stories").font(.title3.weight(.semibold))
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: WTSpacing.lg) {
                    ForEach(news.videos) { day in
                        Button {
                            news.selectedDate = day.date
                        } label: {
                            NewsThumb(video: day, isCurrent: day.date == video.date)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollIndicators(.hidden)
        }
    }
}

struct NewsThumb: View {
    let video: NewsVideo
    let isCurrent: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: WTSpacing.xs) {
            AsyncImage(url: video.posterURL) { image in
                image.resizable().aspectRatio(16 / 9, contentMode: .fill)
            } placeholder: {
                Rectangle().fill(.quaternary)
            }
            .frame(width: 240, height: 135)
            .clipShape(.rect(cornerRadius: 12))
            .overlay {
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(isCurrent ? Color.orange : .clear, lineWidth: 3)
            }
            Text(video.shortDateLabel).font(.caption).foregroundStyle(.secondary)
            Text(video.title).font(.subheadline.weight(.semibold)).lineLimit(2)
        }
        .frame(width: 240, alignment: .leading)
        .contentShape(.rect)
    }
}

/// The system player (subtitles menu, AirPlay, full screen). Swaps the item when the selected day changes.
private struct NewsPlayer: View {
    let video: NewsVideo
    @State private var player = AVPlayer()
    @Environment(\.newsAutoplay) private var autoplay

    var body: some View {
        VideoPlayer(player: player)
            .aspectRatio(16 / 9, contentMode: .fit)
            .clipShape(.rect(cornerRadius: 16))
            .background(.black, in: .rect(cornerRadius: 16))
            .task(id: video.date) {
                guard let url = video.videoURL else { return }
                let item = AVPlayerItem(url: url)
                if autoplay {
                    // Opened with Play with sound: start right away, captions off.
                    await NewsCaptions.turnOff(on: item)
                }
                player.replaceCurrentItem(with: item)
                if autoplay { player.play() }
            }
            .onDisappear { player.pause() }
    }
}

/// Leaves the MP4's subtitle track off even when the system would pick it (Alex doesn't want captions while it plays).
@MainActor
enum NewsCaptions {
    static func turnOff(on item: AVPlayerItem) async {
        guard let group = try? await item.asset.loadMediaSelectionGroup(for: .legible) else { return }
        item.select(nil, in: group)
    }
}

/// A muted, looping, control-less video (the News hero). Shows the poster until the first frame is ready.
struct MutedLoopingVideo: View {
    let url: URL?
    let posterURL: URL?
    var isPaused = false

    @State private var player = AVQueuePlayer()
    @State private var looper: AVPlayerLooper?

    var body: some View {
        ZStack {
            RemoteImage(url: posterURL, maxPixelSize: 1600, contentMode: .fill) { Color.black }
            PlayerLayerView(player: player)   // transparent until the first frame, so the poster shows meanwhile
        }
        .clipped()
        .accessibilityHidden(true)
        .task(id: url) {
            guard let url else { return }
            player.isMuted = true
            player.preventsDisplaySleepDuringVideoPlayback = false
            let item = AVPlayerItem(url: url)
            await NewsCaptions.turnOff(on: item)
            looper = AVPlayerLooper(player: player, templateItem: item)
            if !isPaused { player.play() }
        }
        .onChange(of: isPaused) { _, paused in paused ? player.pause() : player.play() }
        .onDisappear { player.pause() }
        .onAppear { if looper != nil, !isPaused { player.play() } }
    }
}

#if os(macOS)
private struct PlayerLayerView: NSViewRepresentable {
    let player: AVPlayer
    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        let layer = AVPlayerLayer(player: player)
        layer.videoGravity = .resizeAspectFill
        view.layer = layer
        view.wantsLayer = true
        return view
    }
    func updateNSView(_ view: NSView, context: Context) {}
}
#else
private struct PlayerLayerView: UIViewRepresentable {
    let player: AVPlayer

    final class LayerView: UIView {
        override static var layerClass: AnyClass { AVPlayerLayer.self }
        var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
    }

    func makeUIView(context: Context) -> LayerView {
        let view = LayerView()
        view.playerLayer.player = player
        view.playerLayer.videoGravity = .resizeAspectFill
        view.isUserInteractionEnabled = false
        return view
    }
    func updateUIView(_ view: LayerView, context: Context) {}
}
#endif
