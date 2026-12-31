import SwiftUI
import WatchTonightKit

/// 400×225 poster `Button` with the system `.card` lift, focus overlay, star/new badges, context menu and
/// an external title block (UI-SPEC §9). Accessibility lives on the Button; the title block is hidden.
struct ShowPosterCard: View {
    let show: Show
    let isFocused: Bool
    var width: CGFloat = TVLayout.cardWidth
    var showsSubtitle = false
    /// Zoom-transition source for the detail cover (applied inside the label so the `.card` lift keeps working).
    var zoomNamespace: Namespace.ID? = nil
    let onSelect: () -> Void
    let onPlayPause: () -> Void
    var onDetails: (() -> Void)? = nil

    @Environment(ShowStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    private var height: CGFloat { width * 9 / 16 }
    private var playPause: TVDeepLinkOpener.PlayPauseAction? { TVDeepLinkOpener.playPauseAction(for: show) }
    private var isPending: Bool { (store.pendingMutations[show.id] ?? 0) > 0 }

    var body: some View {
        VStack(alignment: .leading, spacing: WTSpacing.md) {
            Button(action: onSelect) {
                artwork.modifier(ZoomSource(id: show.id, namespace: zoomNamespace))
            }
            .buttonStyle(.card)
            .onPlayPauseCommand(perform: playPause == nil ? nil : onPlayPause)
            .claudeSubject(.show(show))
            .contextMenu {
                ShowContextMenu(show: show, onDetails: onDetails ?? onSelect)
            }
            .accessibilityLabel(Text(verbatim: accessibilityLabel))
            .accessibilityValue(Text(verbatim: show.progressSpoken))
            .accessibilityHint(Text("Opens details"))
            .modifier(CardAccessibilityActions(show: show, store: store, playPause: playPause, onPlayPause: onPlayPause))

            titleBlock
                .accessibilityHidden(true)
        }
        .frame(width: width, alignment: .leading)
    }

    private var artwork: some View {
        ShowArtwork(show: show, maxPixelSize: TVLayout.pixels(forWidth: width), cornerRadius: 0)
            .frame(width: width, height: height)
            .overlay {
                if isFocused {
                    Rectangle().fill(PosterFocusOverlay.scrim(reduceTransparency: reduceTransparency))
                        .transition(.opacity)
                }
            }
            .overlay(alignment: .bottom) {
                if isFocused {
                    PosterFocusOverlay(show: show)
                        .transition(.opacity)
                }
            }
            .overlay(alignment: .topTrailing) {
                if show.hasNewEpisodes {
                    NewEpisodesPill().padding(WTSpacing.md).accessibilityHidden(true)
                }
            }
            .overlay(alignment: .topLeading) {
                if show.effectiveIsStarred {
                    Image(systemName: "star.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(WTColor.star)
                        .padding(WTSpacing.sm)
                        .background(Color.black.opacity(0.45), in: Circle())
                        .padding(WTSpacing.md)
                        .symbolEffect(.pulse, isActive: isPending && !reduceMotion)
                        .accessibilityHidden(true)
                }
            }
            .animation(TVMotion.resolved(isFocused ? TVMotion.focusIn : TVMotion.focusOut, reduceMotion: reduceMotion), value: isFocused)
    }

    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: WTSpacing.xs) {
            HStack(alignment: .firstTextBaseline, spacing: WTSpacing.md) {
                Text(show.title)
                    .font(WTFont.cardTitle)
                    .foregroundStyle(isFocused ? .primary : .secondary)
                    .lineLimit(2, reservesSpace: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                TomatoScore(percent: show.ratingPercent)
                    .foregroundStyle(.secondary)
            }
            if showsSubtitle, let relative = show.nextEpisodeRelative {
                Group {
                    if show.effectiveStatus == .waitingForNextSeason {
                        Text("Returns \(relative)")
                    } else {
                        Text("Next episode \(relative)")
                    }
                }
                .font(WTFont.meta)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            }
        }
        .animation(TVMotion.resolved(TVMotion.focusOut, reduceMotion: reduceMotion), value: isFocused)
    }

    private var accessibilityLabel: String {
        var parts = [show.title, show.streamingService.displayName]
        if let caption = show.cardCaptionSpoken { parts.append(caption) }
        if show.hasNewEpisodes { parts.append("New episodes") }
        if show.effectiveIsStarred { parts.append("Starred") }
        return parts.joined(separator: ", ")
    }
}

private struct ZoomSource: ViewModifier {
    let id: Show.ID
    let namespace: Namespace.ID?

    func body(content: Content) -> some View {
        if let namespace { content.wtZoomSource(id: id, in: namespace) } else { content }
    }
}

/// VoiceOver custom actions: Star/Unstar, Mark {status}, Assign to {watcher}, Open / Watch trailer (UI-SPEC §4.1).
private struct CardAccessibilityActions: ViewModifier {
    let show: Show
    let store: ShowStore
    let playPause: TVDeepLinkOpener.PlayPauseAction?
    let onPlayPause: () -> Void

    private var statuses: [ShowStatus] {
        ShowStatus.actionMenuOrder.filter { $0 != show.effectiveStatus }
    }

    func body(content: Content) -> some View {
        content
            .accessibilityActions {
                Button(show.effectiveIsStarred ? "Unstar" : (show.isStarEligible ? "Star" : "Star in Up Next")) {
                    Task {
                        if show.effectiveIsStarred { await store.setStarred(false, for: show) } else { await store.star(show) }
                    }
                }
                ForEach(statuses) { status in
                    Button("Move to \(status.menuName)") { Task { await store.setStatus(status, for: show) } }
                }
                ForEach(Watcher.allCases.filter { $0 != show.effectiveWatcher }) { watcher in
                    Button("Assign to \(watcher.displayName)") { Task { await store.setWatcher(watcher, for: show) } }
                }
                if let playPause {
                    switch playPause {
                    case .open(let plan): Button(plan.label, action: onPlayPause)
                    case .trailer: Button("Watch trailer", action: onPlayPause)
                    }
                }
            }
    }
}
