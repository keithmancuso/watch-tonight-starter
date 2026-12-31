import SwiftUI
import WatchTonightKit

/// What a card needs from its grid: the detail sequence it belongs to and the zoom namespace.
struct ShowCardContext {
    var sequence: [Show]
    var namespace: Namespace.ID?
}

/// Grid card (UI-SPEC §4.1). `ZStack` of a `Button` (artwork + caption) with `StarBadge` and `StatusMenuButton`
/// as overlay siblings outside the label; one accessibility element with custom actions.
struct ShowCardView: View {
    let show: Show
    let context: ShowCardContext

    @Environment(ShowStore.self) private var store
    @Environment(\.openDetail) private var openDetail
    @Environment(\.openURL) private var openURL
    @State private var launcher = DeepLinkLauncher()

    private var isPending: Bool { (store.pendingMutations[show.id] ?? 0) > 0 }
    private var meta: String { show.cardCaption ?? show.streamingService.displayName }
    private var airsSoon: Bool {
        guard let date = show.nextEpisodeDate else { return false }
        return date.timeIntervalSinceNow < 7 * 86_400
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Button { open() } label: { label }
                .buttonStyle(CardButtonStyle())
                .contextMenu {
                    ShowContextMenu(show: show, sequence: context.sequence, launcher: launcher)
                } preview: {
                    CardPreview(show: show)
                }
        }
        .overlay(alignment: .topLeading) {
            if show.isStarEligible {
                StarBadge(isStarred: show.effectiveIsStarred, isUpdating: isPending, action: handleStar)
                    .padding(WTSpacing.sm)
                    .accessibilityHidden(true)
            }
        }
        .overlay(alignment: .bottomTrailing) {
            StatusMenuButton(show: show, sequence: context.sequence, launcher: launcher)
                .accessibilityHidden(true)
        }
        .modifier(ZoomSource(id: show.id, namespace: context.namespace))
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
            ShowArtwork(show: show, maxPixelSize: 640, cornerRadius: WTRadius.card)
                .overlay(alignment: .topTrailing) {
                    if show.hasNewEpisodes {
                        NewEpisodesBadge().padding(WTSpacing.sm)
                    } else if airsSoon {
                        Image(systemName: "calendar")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(WTSpacing.xs + 1)
                            .background(Color.black.opacity(0.45), in: Circle())
                            .padding(WTSpacing.sm)
                    }
                }
            VStack(alignment: .leading, spacing: WTSpacing.xs) {
                Text(show.title)
                    .font(WTFont.cardTitle)
                    .foregroundStyle(.primary)
                    .lineLimit(2, reservesSpace: true)
                    .multilineTextAlignment(.leading)
                HStack(spacing: WTSpacing.xs + 2) {
                    ServiceDot(show.streamingService)
                    Text(meta)
                        .font(WTFont.meta)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .padding(.top, WTSpacing.sm)
            .padding(.horizontal, WTSpacing.xs)
            .padding(.trailing, 40)        // room for the overlaid status menu button
            .padding(.bottom, WTSpacing.sm)
        }
        .contentShape(.rect(cornerRadius: WTRadius.card))
    }

    private var accessibilityLabel: String {
        var parts = [show.title, show.streamingService.displayName]
        if let caption = show.cardCaptionSpoken { parts.append(caption) }
        if show.hasNewEpisodes { parts.append("New episodes") }
        if show.effectiveIsStarred { parts.append("Starred") }
        return parts.joined(separator: ", ")
    }

    private func open() {
        openDetail(show, in: context.sequence)
    }

    private func handleStar(_ request: StarBadge.Request) {
        switch request {
        case .star: Task { await store.setStarred(true, for: show) }
        case .unstar: Task { await store.setStarred(false, for: show) }
        }
    }
}

/// `wtZoomSource` only when the enclosing stack provided a namespace (shared with `TrayCardView`).
struct ZoomSource: ViewModifier {
    let id: Show.ID
    let namespace: Namespace.ID?

    func body(content: Content) -> some View {
        if let namespace {
            content.wtZoomSource(id: id, in: namespace)
        } else {
            content
        }
    }
}

/// Context-menu preview: artwork 320 wide with a title overlay.
private struct CardPreview: View {
    let show: Show

    var body: some View {
        ShowArtwork(show: show, maxPixelSize: 800, cornerRadius: 0)
            .frame(width: 320)
            .overlay(alignment: .bottomLeading) {
                VStack(alignment: .leading, spacing: WTSpacing.xxs) {
                    Text(show.title).font(.headline).foregroundStyle(.white).lineLimit(2)
                    Text(show.cardCaption ?? show.streamingService.displayName)
                        .font(.caption).foregroundStyle(.white.opacity(0.85))
                }
                .padding(WTSpacing.md)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(LinearGradient(colors: [.clear, .black.opacity(0.75)], startPoint: .top, endPoint: .bottom))
            }
            .environment(\.colorScheme, .dark)
    }
}
