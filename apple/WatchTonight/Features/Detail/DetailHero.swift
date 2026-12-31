import SwiftUI
import WatchTonightKit

/// 16:9 hero (UI-SPEC §6.5 item 1): artwork capped at 280 pt tall (360 on wide layouts), top gradient for the
/// glass controls, bottom gradient under the service eyebrow + title. Context menu = card menu.
/// `topInset` > 0 when the hero runs under the status bar (iPhone cover): the artwork grows by that much and the
/// controls stay inside the safe area.
struct DetailHero: View {
    let show: Show
    let width: CGFloat
    let presentation: DetailPresentationStyle
    let navigation: DetailNavigationActions
    let launcher: DeepLinkLauncher
    var topInset: CGFloat = 0

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(ShowStore.self) private var store
    @State private var confirmingRemove = false

    private var height: CGFloat {
        let natural = max(width, 1) * 9 / 16
        return min(natural, width >= ShowDetailView.twoColumnThreshold * 0.56 ? 360 : 280) + topInset
    }

    private var titleLines: Int { show.title.count > 40 ? 3 : 2 }

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            RemoteImage(url: show.thumbnailURL, maxPixelSize: 1600, contentMode: .fill) {
                ArtworkPlaceholder()
            }
            .frame(height: height)
            .frame(maxWidth: .infinity)
            .clipped()
            .backgroundExtensionEffect()
            .accessibilityHidden(true)

            LinearGradient(
                stops: [
                    .init(color: .black.opacity(0.5), location: 0),
                    .init(color: .clear, location: 0.35),
                    .init(color: .clear, location: 0.55),
                    .init(color: .black.opacity(0.75), location: 1),
                ],
                startPoint: .top, endPoint: .bottom
            )
            .allowsHitTesting(false)
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: WTSpacing.xs) {
                Text(show.streamingService.displayName)
                    .font(.caption.weight(.medium))
                    .textCase(.uppercase)
                    .tracking(WTFont.eyebrowTracking)
                    .foregroundStyle(.white.opacity(0.7))
                Text(show.title)
                    .font(.title2.bold())
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.6), radius: 2, y: 1)
                    .lineLimit(titleLines)
                    .minimumScaleFactor(0.8)
                    .multilineTextAlignment(.leading)
            }
            .padding(WTSpacing.lg)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
        }
        .frame(height: height)
        .overlay(alignment: .top) {
            DetailHeroControls(
                showsClose: presentation == .cover,
                hasNewEpisodes: show.hasNewEpisodes,
                navigation: navigation,
                close: { dismiss() }
            )
            .padding(WTSpacing.md)
            .padding(.top, topInset)
        }
        .environment(\.colorScheme, .dark)
        .contentShape(Rectangle())
        .contextMenu { ShowContextMenu(show: show, launcher: launcher, onRemove: { _ in confirmingRemove = true }) }
        .animation(WTMotion.resolved(WTMotion.fade, reduceMotion: reduceMotion), value: show.id)
        .confirmationDialog("Remove “\(show.title)”?", isPresented: $confirmingRemove, titleVisibility: .visible) {
            Button("Remove", role: .destructive) {
                Task {
                    if await store.delete(show) { dismiss() }
                }
            }
        } message: {
            Text("This removes the show and its progress from Watch Tonight. The next scrape adds it back if it is still in your \(show.streamingService.displayName) continue-watching list.")
        }
    }
}
