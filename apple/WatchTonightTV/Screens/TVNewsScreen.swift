import AVKit
import SwiftUI
import WatchTonightKit

/// News tab (tvOS): the newest story's tile; selecting it plays the newest story full screen in the system player.
/// (Until 2026-12-29 the tile sat on New, under the What's New billboard.)
struct TVNewsTab: View {
    @Environment(NewsStore.self) private var news
    @State private var playing = false

    var body: some View {
        Group {
            if let video = news.videos.first {
                TVNewsTeaser(video: video, earlierCount: news.videos.count - 1) { playing = true }
                    .padding(.horizontal, TVLayout.safeHorizontal)
                    .focusSection()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if case .failed(let message) = news.phase {
                EmptyState(kind: .error(message: message), primary: { Task { await news.load() } })
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if news.phase == .loaded {
                ContentUnavailableView("No story yet today", systemImage: "newspaper",
                                       description: Text("The Top Story video lands here every morning."))
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .fullScreenCover(isPresented: $playing) {
            TVNewsPlayer(videos: news.videos).ignoresSafeArea().claudeBarBlocked()
        }
        .task { await news.loadIfNeeded() }
    }
}

/// The daily narrated Top Story video tile (2026-11-22); selecting it plays the newest story full screen in the
/// system player. Inside the player,
/// "Previous Day" / "Next Day" buttons (contextual actions, also in the transport bar's menu) step through the
/// earlier days without leaving playback. Menu closes the player.
struct TVNewsTeaser: View {
    let video: NewsVideo
    let earlierCount: Int
    let play: () -> Void

    var body: some View {
        Button(action: play) {
            HStack(alignment: .center, spacing: 56) {
                ZStack {
                    AsyncImage(url: video.posterURL) { image in
                        image.resizable().aspectRatio(16 / 9, contentMode: .fill)
                    } placeholder: {
                        Rectangle().fill(.white.opacity(0.08))
                    }
                    Image(systemName: "play.fill")
                        .font(.system(size: 44, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(28)
                        .background(.black.opacity(0.55), in: Circle())
                }
                .frame(width: 640, height: 360)
                .clipShape(.rect(cornerRadius: TVLayout.cardRadius - 8))
                VStack(alignment: .leading, spacing: 14) {
                    Text(verbatim: "THE TOP STORY · \(video.shortDateLabel.uppercased()) · \(video.durationLabel)")
                        .font(.caption.weight(.bold))
                        .tracking(3)
                        .foregroundStyle(.orange)
                    Text(verbatim: video.title)
                        .font(.system(size: 56, weight: .black, design: .serif))
                        .lineLimit(2)
                    Text(verbatim: video.summary)
                        .font(.callout)
                        .foregroundStyle(.white.opacity(0.72))
                        .fixedSize(horizontal: false, vertical: true)
                    if earlierCount > 0 {
                        Label(earlierCount == 1 ? "1 earlier day in the player" : "\(earlierCount) earlier days in the player",
                              systemImage: "calendar")
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.55))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(40)
            .foregroundStyle(.white)
            .background(Color(white: 0.07), in: RoundedRectangle(cornerRadius: TVLayout.cardRadius))
        }
        .buttonStyle(WTFocusStyle(scale: 1.02, cornerRadius: TVLayout.cardRadius))
        .accessibilityLabel(Text(verbatim: "The Top Story, \(video.longDateLabel). \(video.title). \(video.summary)"))
        .accessibilityHint(Text("Plays the video"))
    }
}

/// The system player, full screen, playing `videos[startIndex]` on appear (videos are newest first).
struct TVNewsPlayer: UIViewControllerRepresentable {
    let videos: [NewsVideo]
    var startIndex = 0

    func makeCoordinator() -> Coordinator { Coordinator(videos: videos, index: startIndex) }

    func makeUIViewController(context: Context) -> AVPlayerViewController {
        let controller = AVPlayerViewController()
        context.coordinator.attach(to: controller)
        return controller
    }

    func updateUIViewController(_ controller: AVPlayerViewController, context: Context) {}

    static func dismantleUIViewController(_ controller: AVPlayerViewController, coordinator: Coordinator) {
        coordinator.player.pause()
    }

    @MainActor
    final class Coordinator {
        let videos: [NewsVideo]
        private(set) var index: Int
        let player = AVPlayer()
        private weak var controller: AVPlayerViewController?

        init(videos: [NewsVideo], index: Int) {
            self.videos = videos
            self.index = min(max(index, 0), max(videos.count - 1, 0))
        }

        func attach(to controller: AVPlayerViewController) {
            self.controller = controller
            controller.player = player
            show(index)
        }

        /// Older is a higher index.
        private func show(_ newIndex: Int) {
            guard videos.indices.contains(newIndex), let url = videos[newIndex].videoURL else { return }
            index = newIndex
            let video = videos[newIndex]
            let item = AVPlayerItem(url: url)
            item.externalMetadata = [
                Self.metadata(.commonIdentifierTitle, video.title),
                Self.metadata(.iTunesMetadataTrackSubTitle, "The Top Story · \(video.longDateLabel)"),
                Self.metadata(.commonIdentifierDescription, video.summary),
            ]
            player.replaceCurrentItem(with: item)
            player.play()
            refreshActions()
        }

        private func refreshActions() {
            var actions: [UIAction] = []
            if index + 1 < videos.count {
                let older = videos[index + 1]
                actions.append(UIAction(title: "Previous Day", subtitle: older.shortDateLabel,
                                        image: UIImage(systemName: "chevron.backward")) { [weak self] _ in
                    guard let self else { return }
                    self.show(self.index + 1)
                })
            }
            if index > 0 {
                let newer = videos[index - 1]
                actions.append(UIAction(title: "Next Day", subtitle: newer.shortDateLabel,
                                        image: UIImage(systemName: "chevron.forward")) { [weak self] _ in
                    guard let self else { return }
                    self.show(self.index - 1)
                })
            }
            controller?.contextualActions = actions
            controller?.transportBarCustomMenuItems = actions
        }

        private static func metadata(_ identifier: AVMetadataIdentifier, _ value: String) -> AVMetadataItem {
            let item = AVMutableMetadataItem()
            item.identifier = identifier
            item.value = value as NSString
            item.extendedLanguageTag = "und"
            return item
        }
    }
}
