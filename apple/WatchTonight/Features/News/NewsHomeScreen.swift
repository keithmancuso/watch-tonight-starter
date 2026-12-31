import AVKit
import SwiftUI
import WatchTonightKit

/// iPhone News tab (2026-12-29), laid out like the Frame TV app: today's Top Story fills the top and plays silently on
/// a loop, with Play with sound; then the earlier Top Story videos, then live San Francisco and national news channels.
/// Playing a story opens the full News page (player with sound and no captions, summary, sources). Always dark.
struct NewsHomeScreen: View {
    @Environment(NewsStore.self) private var news
    @Environment(LiveNewsStore.self) private var live
    @State private var playing: NewsVideo?
    @State private var width: CGFloat = 0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: WTSpacing.xxl) {
                hero
                if news.videos.count > 0 {
                    stories
                }
                ForEach(LiveNewsChannel.Group.allCases, id: \.self) { group in
                    LiveChannelRow(group: group)
                }
            }
            .padding(.bottom, WTSpacing.xxxl)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .navigationTitle(AppTab.news.title)
        .modifier(LibraryTitleMode(inline: true))
        .background(Color.black.ignoresSafeArea())
        .environment(\.colorScheme, .dark)
        .task { await news.loadIfNeeded() }
        .task { await live.refreshAll() }
        .refreshable {
            async let videos: Void = news.load()
            async let channels: Void = live.refreshAll()
            _ = await (videos, channels)
        }
        .sheet(item: $playing) { video in
            NavigationStack {
                NewsScreen()
                    .environment(\.newsAutoplay, true)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Done") { playing = nil }
                        }
                    }
            }
            .environment(\.colorScheme, .dark)
            .onAppear { news.selectedDate = video.date }
        }
    }

    @ViewBuilder
    private var hero: some View {
        if let video = news.videos.first {
            ZStack(alignment: .bottomLeading) {
                MutedLoopingVideo(url: video.videoURL, posterURL: video.posterURL, isPaused: playing != nil)
                    .aspectRatio(16 / 9, contentMode: .fit)
                    .frame(maxWidth: .infinity)
                    .overlay {
                        LinearGradient(colors: [.clear, .clear, .black.opacity(0.85)], startPoint: .top, endPoint: .bottom)
                            .allowsHitTesting(false)
                    }
                    .onTapGesture { play(video) }
                Button { play(video) } label: {
                    Label("Play with sound", systemImage: "play.fill")
                        .font(.headline)
                        .foregroundStyle(.black)
                        .padding(.horizontal, WTSpacing.lg)
                        .padding(.vertical, WTSpacing.sm + WTSpacing.xxs)
                        .background(.white, in: Capsule())
                }
                .buttonStyle(.plain)
                .padding(WTSpacing.lg)
            }
            VStack(alignment: .leading, spacing: WTSpacing.xs) {
                Text("Today\u{2019}s Top Story · \(video.durationLabel)")
                    .font(.caption.weight(.semibold))
                    .textCase(.uppercase)
                    .foregroundStyle(.orange)
                Text(verbatim: video.title)
                    .font(.system(.title, design: .serif).weight(.bold))
                Text(verbatim: video.summary)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
            }
            .padding(.horizontal, WTSpacing.lg)
            .padding(.top, -WTSpacing.md)
        } else {
            VStack(alignment: .leading, spacing: WTSpacing.sm) {
                Text("News").font(.largeTitle.bold())
                switch news.phase {
                case .failed(let message): Text(verbatim: message).foregroundStyle(.secondary)
                case .loaded: Text("No story videos yet. A new one is made every morning.").foregroundStyle(.secondary)
                case .idle, .loading: Text("Loading the daily stories\u{2026}").foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, WTSpacing.lg)
            .padding(.top, WTSpacing.xl)
        }
    }

    private var stories: some View {
        VStack(alignment: .leading, spacing: WTSpacing.md) {
            NewsRowHeader(title: "Top Story videos", count: news.videos.count)
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: WTSpacing.md) {
                    ForEach(news.videos) { video in
                        Button { play(video) } label: { StoryCard(video: video) }
                            .buttonStyle(CardButtonStyle())
                            .containerRelativeFrame(.horizontal, count: 5, span: 3, spacing: WTSpacing.md)
                            .accessibilityLabel(Text(verbatim: "\(video.title), \(video.shortDateLabel), \(video.durationLabel)"))
                    }
                }
                .scrollTargetLayout()
                .padding(.horizontal, WTSpacing.lg)
            }
            .scrollTargetBehavior(.viewAligned)
            .scrollIndicators(.hidden)
            .scrollClipDisabled()
        }
    }

    private func play(_ video: NewsVideo) {
        news.selectedDate = video.date
        playing = video
    }
}

private struct NewsRowHeader: View {
    let title: String
    var count: Int?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: WTSpacing.sm) {
            Text(verbatim: title).font(.title2.bold())
            if let count {
                Text(count, format: .number).font(.headline).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, WTSpacing.lg)
    }
}

private struct StoryCard: View {
    let video: NewsVideo

    var body: some View {
        VStack(alignment: .leading, spacing: WTSpacing.xs) {
            Color.clear
                .aspectRatio(16 / 9, contentMode: .fit)
                .overlay {
                    RemoteImage(url: video.posterURL, maxPixelSize: 800, contentMode: .fill) { ArtworkPlaceholder() }
                }
                .clipShape(RoundedRectangle(cornerRadius: WTRadius.card, style: .continuous))
                .overlay(alignment: .bottomLeading) {
                    Label(video.durationLabel, systemImage: "play.fill")
                        .font(.caption.weight(.bold))
                        .padding(.horizontal, WTSpacing.sm)
                        .padding(.vertical, WTSpacing.xxs + 1)
                        .background(.black.opacity(0.65), in: Capsule())
                        .padding(WTSpacing.sm)
                }
            Text(verbatim: video.title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary)
                .lineLimit(1)
            Text(verbatim: video.shortDateLabel)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

/// One row of live channels. YouTube channels show the live stream's thumbnail and title once the lookup answers;
/// a tap looks again and opens the stream in the YouTube app. The rest open their station's live page.
private struct LiveChannelRow: View {
    let group: LiveNewsChannel.Group

    @Environment(LiveNewsStore.self) private var live
    @Environment(\.openURL) private var openURL
    @State private var launcher = DeepLinkLauncher()
    @State private var notLive: LiveNewsChannel?

    var body: some View {
        VStack(alignment: .leading, spacing: WTSpacing.md) {
            NewsRowHeader(title: group.title)
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: WTSpacing.md) {
                    ForEach(LiveNewsChannel.channels(in: group)) { channel in
                        Button { open(channel) } label: { LiveChannelCard(channel: channel, state: live.state(for: channel)) }
                            .buttonStyle(CardButtonStyle())
                            .containerRelativeFrame(.horizontal, count: ShowTray.widthDenominator, span: ShowTray.widthSpan, spacing: WTSpacing.md)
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
        .alert(Text("\(notLive?.name ?? "") isn\u{2019}t live on YouTube right now"), isPresented: Binding(
            get: { notLive != nil }, set: { if !$0 { notLive = nil } }
        )) {
            if let url = notLive?.liveLookupURL {
                Button("Open the channel") { openURL(url) }
            }
            Button("OK", role: .cancel) {}
        }
    }

    private func open(_ channel: LiveNewsChannel) {
        if let url = channel.webURL {
            openURL(url)
            return
        }
        Task {
            let state = await live.resolve(channel, force: true)
            if let id = state?.videoID {
                await launcher.open(DeepLinkResolver.youTubePlan(videoID: id), openURL: openURL)
            } else if let url = channel.liveLookupURL, state == nil {
                openURL(url)                    // couldn't ask YouTube: let the YouTube app sort it out
            } else {
                notLive = channel
            }
        }
    }
}

private struct LiveChannelCard: View {
    let channel: LiveNewsChannel
    let state: LiveStreamState?

    private var subtitle: String {
        if let state, state.isLive { return state.title.isEmpty ? "Live now" : state.title }
        if state != nil, channel.youtubeHandle != nil { return "Not live right now" }
        return channel.note
    }

    var body: some View {
        VStack(alignment: .leading, spacing: WTSpacing.xs) {
            ZStack {
                Rectangle().fill(Color(hexString: channel.colorHex))
                if let url = state?.thumbnailURL {
                    RemoteImage(url: url, maxPixelSize: 640, contentMode: .fill) { Color.clear }
                } else {
                    Text(verbatim: channel.name)
                        .font(.headline.weight(.heavy))
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.white)
                        .padding(WTSpacing.sm)
                }
            }
            .aspectRatio(16 / 9, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: WTRadius.card, style: .continuous))
            .overlay(alignment: .topLeading) {
                if state?.isLive == true {
                    Text("LIVE")
                        .font(.caption2.weight(.heavy))
                        .foregroundStyle(.white)
                        .padding(.horizontal, WTSpacing.xs + 2)
                        .padding(.vertical, 2)
                        .background(.red, in: RoundedRectangle(cornerRadius: 4))
                        .padding(WTSpacing.sm)
                }
            }
            .opacity(state != nil && state?.isLive == false ? 0.6 : 1)
            Text(verbatim: channel.name)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary)
                .lineLimit(1)
            Text(verbatim: subtitle)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(channel.name), \(subtitle)"))
        .accessibilityHint(Text("Opens the live stream"))
    }
}

extension EnvironmentValues {
    /// The News page's player starts on its own (it was opened with Play with sound).
    @Entry var newsAutoplay = false
}
