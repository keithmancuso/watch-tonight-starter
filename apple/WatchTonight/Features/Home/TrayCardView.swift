import SwiftUI
import WatchTonightKit

/// Home tray card (UI-SPEC §5): a card-colored container with 16:9 artwork on top (New badge, star) and a
/// two-line caption — title over service dot + `S2 E7` / next-episode meta. Status changes live in the
/// context menu and detail; there is no inline status button. Same accessibility contract as `ShowCardView`:
/// one element, custom actions.
struct TrayCardView: View {
    let show: Show
    let list: HomeList
    let sequence: [Show]
    var namespace: Namespace.ID?

    @Environment(ShowStore.self) private var store
    @Environment(\.openDetail) private var openDetail
    @State private var launcher = DeepLinkLauncher()

    private var isPending: Bool { (store.pendingMutations[show.id] ?? 0) > 0 }

    /// Next-episode date when known, else critic scores for queued shows, else progress, else the service name.
    private var meta: String { show.cardCaption ?? show.streamingService.displayName }

    var body: some View {
        Button { open() } label: { label }
            .buttonStyle(CardButtonStyle())
            .contextMenu { ShowContextMenu(show: show, sequence: sequence, launcher: launcher) }
            .overlay(alignment: .topTrailing) {
                if show.isStarEligible {
                    StarBadge(isStarred: show.effectiveIsStarred, isUpdating: isPending, action: handleStar)
                        .padding(WTSpacing.sm)
                        .accessibilityHidden(true)
                }
            }
            .modifier(ZoomSource(id: show.id, namespace: namespace))
            .modifier(PlatformCardChrome())
            .deepLinkFailureDialog(launcher)
            .sensoryFeedback(.impact(flexibility: .soft), trigger: show.effectiveIsStarred)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: accessibilityLabel))
            .accessibilityAddTraits(.isButton)
            .accessibilityHint(Text("Opens details"))
            .accessibilityAction { open() }
            .accessibilityActions { ShowAccessibilityActions(show: show, launcher: launcher) }
    }

    private var label: some View {
        VStack(alignment: .leading, spacing: 0) {
            ShowArtwork(show: show, maxPixelSize: 800, cornerRadius: 0)
                .overlay(alignment: .topLeading) {
                    if show.hasNewEpisodes {
                        NewEpisodesBadge().padding(WTSpacing.sm)
                    }
                }
            VStack(alignment: .leading, spacing: WTSpacing.xxs) {
                Text(show.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                HStack(spacing: WTSpacing.xs + 1) {
                    ServiceDot(show.streamingService, size: 6)
                    Text(meta)
                }
                .font(WTFont.meta)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            }
            .padding(.horizontal, WTSpacing.md - 2)
            .padding(.vertical, WTSpacing.sm)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(WTColor.card)
        .clipShape(RoundedRectangle(cornerRadius: WTRadius.card, style: .continuous))
        .contentShape(.rect(cornerRadius: WTRadius.card))
    }

    private var accessibilityLabel: String {
        var parts = [show.title, show.streamingService.displayName, show.effectiveStatus.displayName]
        if let caption = show.cardCaptionSpoken { parts.append(caption) }
        if show.hasNewEpisodes { parts.append("New episodes") }
        if show.effectiveIsStarred { parts.append("Starred") }
        return parts.joined(separator: ", ")
    }

    private func open() {
        openDetail(show, in: sequence)
    }

    private func handleStar(_ request: StarBadge.Request) {
        switch request {
        case .star: Task { await store.setStarred(true, for: show) }
        case .unstar: Task { await store.setStarred(false, for: show) }
        }
    }
}
