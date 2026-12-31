import SwiftUI
import WatchTonightKit

/// One page of the detail carousel (UI-SPEC §9): artwork fills the card, a bottom gradient carries the pills,
/// title, meta, next-episode line, the action row and the caption footer. The upper region is a focusable
/// "hero" button (Select = open in the service, or the trailer for Up Next; long-press = context menu); the
/// action row sits below it so up/down moves between the two and left/right walks the buttons or the carousel.
struct TVDetailCard: View {
    let show: Show
    let deepLinks: TVDeepLinkOpener
    /// Screen-level focus state keyed by show: this card's primary action button binds to its own id.
    let primaryFocus: FocusState<Show.ID?>.Binding

    @Environment(ShowStore.self) private var store
    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @FocusState private var heroFocused: Bool

    private var plan: DeepLinkPlan? { DeepLinkResolver.plan(for: show) }
    private var trailer: DeepLinkPlan? { DeepLinkResolver.trailerPlan(for: show) }
    private var playPause: TVDeepLinkOpener.PlayPauseAction? { TVDeepLinkOpener.playPauseAction(for: show) }
    private var isPending: Bool { (store.pendingMutations[show.id] ?? 0) > 0 }
    private var statuses: [ShowStatus] {
        ShowStatus.menuOrder.filter { $0 != .recommended || show.effectiveStatus == .recommended }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            hero
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            textBlock
                .padding(.horizontal, TVLayout.detailCardInsetText)
                .padding(.bottom, TVLayout.detailCardInsetText)
        }
        .frame(width: TVLayout.detailCardWidth, height: TVLayout.detailCardHeight)
        .background { artwork }
        .clipShape(RoundedRectangle(cornerRadius: TVLayout.detailCardRadius, style: .continuous))
        .onPlayPauseCommand(perform: playPause == nil ? nil : { deepLinks.playPause(show, openURL: openURL) })
        .claudeSubject(.show(show))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: show.title))
    }

    // MARK: Artwork

    private var artwork: some View {
        ShowArtwork(show: show, maxPixelSize: TVLayout.pixels(forWidth: TVLayout.detailCardWidth), cornerRadius: 0)
            .frame(width: TVLayout.detailCardWidth)
            .frame(height: TVLayout.detailCardHeight, alignment: .top)
            .scaleEffect(heroFocused && !reduceMotion ? 1.03 : 1)
            .clipped()
            .overlay { gradient }
            .animation(TVMotion.resolved(heroFocused ? TVMotion.focusIn : TVMotion.focusOut, reduceMotion: reduceMotion),
                       value: heroFocused)
    }

    private var gradient: some View {
        LinearGradient(
            stops: [
                .init(color: .clear, location: 0.28),
                .init(color: .black.opacity(reduceTransparency ? 0.85 : 0.6), location: 0.62),
                .init(color: .black.opacity(reduceTransparency ? 1 : 0.94), location: 1)
            ],
            startPoint: .top, endPoint: .bottom
        )
    }

    // MARK: Hero (focusable upper region)

    private var hero: some View {
        Button {
            deepLinks.playPause(show, openURL: openURL)
        } label: {
            Color.clear.contentShape(Rectangle())
        }
        .buttonStyle(HeroFocusStyle(hint: playPause?.hint))
        .focused($heroFocused)
        .disabled(playPause == nil)
        .contextMenu { ShowContextMenu(show: show, onDetails: nil) }
        .accessibilityLabel(Text(verbatim: "\(show.title) artwork"))
        .accessibilityHint(Text(playPause.map { $0.plan.label } ?? "No app link available"))
    }

    /// Star toggle in the same grey capsule family as the action rows (circular); yellow when starred.
    private var starButton: some View {
        Button {
            Task {
                if show.effectiveIsStarred { await store.setStarred(false, for: show) } else { await store.star(show) }
            }
        } label: {
            Image(systemName: show.effectiveIsStarred ? "star.fill" : "star")
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(show.effectiveIsStarred ? AnyShapeStyle(WTColor.star) : AnyShapeStyle(.primary))
                .frame(width: 24, height: 24)
                .contentTransition(.symbolEffect(.replace))
                .symbolEffect(.pulse, isActive: isPending && !reduceMotion)
        }
        .buttonStyle(TVMonoButtonStyle(circular: true))
        .accessibilityLabel(Text(show.effectiveIsStarred ? "Starred" : "Star"))
        .accessibilityHint(Text(show.effectiveIsStarred ? "Removes the star" : "Stars this show"))
    }

    // MARK: Text block

    private var textBlock: some View {
        VStack(alignment: .leading, spacing: WTSpacing.lg) {
            HStack(spacing: WTSpacing.md) {
                ServicePill(service: show.streamingService)
                if show.hasNewEpisodes { NewEpisodesPill() }
                starButton
            }
            Text(show.title)
                .font(.largeTitle.bold())
                .lineLimit(2)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: TVLayout.detailTextWidth, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
            Text(meta)
                .font(.callout)
                .foregroundStyle(.secondary)
            if let next = show.nextEpisodeSummary {
                Label(next, systemImage: "calendar")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            actions
                .padding(.top, WTSpacing.sm)
            Text(footer)
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .environment(\.colorScheme, .dark)
        .disabled(isPending)
    }

    /// "Open in {Service}" sits alone on the first row so left/right from it moves straight to the neighbouring
    /// card; the trailer and the status / watcher menus share the second row.
    private var actions: some View {
        VStack(alignment: .leading, spacing: TVLayout.detailActionGap) {
            if let plan {
                Button {
                    deepLinks.open(plan, openURL: openURL)
                } label: {
                    Label(plan.label, systemImage: "arrow.up.right.square")
                        .frame(width: TVLayout.detailPrimaryButtonWidth)
                }
                .buttonStyle(TVMonoButtonStyle())
                .focused(primaryFocus, equals: show.id)
                .accessibilityHint(Text("Opens \(plan.service.appName) on this Apple TV"))
            }
            secondaryRow
        }
    }

    private var secondaryRow: some View {
        HStack(spacing: TVLayout.detailActionGap) {
            if let trailer {
                Button {
                    deepLinks.open(trailer, openURL: openURL)
                } label: {
                    Label("Watch Trailer", systemImage: "play.rectangle.fill")
                        .frame(width: TVLayout.detailSecondaryButtonWidth)
                }
                .buttonStyle(TVMonoButtonStyle())
                .modifier(PrimaryFocus(binding: primaryFocus, id: show.id, isPrimary: plan == nil))
            }
            statusMenu
                .modifier(PrimaryFocus(binding: primaryFocus, id: show.id, isPrimary: plan == nil && trailer == nil))
            watcherMenu
        }
    }

    private var statusMenu: some View {
        Menu {
            Picker("Status", selection: Binding(get: { show.effectiveStatus }, set: { status in
                guard status != show.effectiveStatus else { return }
                Task { await store.setStatus(status, for: show) }
            })) {
                ForEach(statuses) { Label($0.displayName, systemImage: $0.systemImage).tag($0) }
            }
            .pickerStyle(.inline)
        } label: {
            Label(show.effectiveStatus.displayName, systemImage: show.effectiveStatus.systemImage)
                .frame(width: TVLayout.detailMenuButtonWidth)
        }
        .buttonStyle(TVMonoButtonStyle())
        .accessibilityLabel(Text("Status"))
        .accessibilityValue(Text(verbatim: show.effectiveStatus.displayName))
    }

    private var watcherMenu: some View {
        Menu {
            Picker("Watcher", selection: Binding(get: { show.effectiveWatcher }, set: { watcher in
                guard watcher != show.effectiveWatcher else { return }
                Task { await store.setWatcher(watcher, for: show) }
            })) {
                ForEach(Watcher.allCases) { watcher in
                    Label(watcher.displayName, systemImage: watcher.systemImage)
                        .tag(watcher)
                }
            }
            .pickerStyle(.inline)
        } label: {
            Label(show.effectiveWatcher.displayName, systemImage: show.effectiveWatcher.systemImage)
                .frame(width: TVLayout.detailMenuButtonWidth)
        }
        .buttonStyle(TVMonoButtonStyle())
        .accessibilityLabel(Text("Watcher"))
        .accessibilityValue(Text(verbatim: show.effectiveWatcher.displayName))
    }

    private var meta: String {
        var parts: [String] = []
        if let progress = show.displayProgress { parts.append(progress) }
        if let ratings = show.ratingsSummary { parts.append(ratings) }
        parts.append(show.effectiveWatcher.displayName)
        parts.append(show.effectiveStatus.displayName)
        return parts.joined(separator: " · ")
    }

    private var footer: String {
        let style = Date.FormatStyle().month(.abbreviated).day()
        var parts = ["Added \(show.createdAt.formatted(style))"]
        if let last = show.lastProgressDate { parts.append("Last progress \(last.formatted(style))") }
        return parts.joined(separator: " · ")
    }
}

/// Binds the screen's primary-focus state to this button only when it is the card's first available action.
private struct PrimaryFocus: ViewModifier {
    let binding: FocusState<Show.ID?>.Binding
    let id: Show.ID
    let isPrimary: Bool

    func body(content: Content) -> some View {
        if isPrimary { content.focused(binding, equals: id) } else { content }
    }
}

/// Invisible focusable region over the artwork: focus shows a centred glass "Open" / "Trailer" hint
/// (the card's artwork lifts 3% behind it); no lift, no ring, so the card stays edge-to-edge.
private struct HeroFocusStyle: ButtonStyle {
    let hint: LocalizedStringKey?

    func makeBody(configuration: Configuration) -> some View {
        FocusBody(configuration: configuration, hint: hint)
    }

    private struct FocusBody: View {
        let configuration: Configuration
        let hint: LocalizedStringKey?
        @Environment(\.isFocused) private var isFocused
        @Environment(\.accessibilityReduceMotion) private var reduceMotion

        var body: some View {
            configuration.label
                .overlay {
                    if isFocused, let hint {
                        Label(hint, systemImage: "playpause.fill")
                            .font(.callout.weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, WTSpacing.xl)
                            .padding(.vertical, WTSpacing.md)
                            .background(.black.opacity(0.55), in: Capsule())
                            .overlay(Capsule().strokeBorder(.white.opacity(0.35), lineWidth: 1))
                            .scaleEffect(configuration.isPressed ? 0.96 : 1)
                            .transition(.opacity)
                    }
                }
                .animation(TVMotion.resolved(isFocused ? TVMotion.focusIn : TVMotion.focusOut, reduceMotion: reduceMotion),
                           value: isFocused)
        }
    }
}
