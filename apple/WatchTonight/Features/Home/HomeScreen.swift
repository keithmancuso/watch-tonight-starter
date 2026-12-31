import SwiftUI
import WatchTonightKit

/// iPhone Watching tab (UI-SPEC §5), laid out like the Frame TV app since 2026-12-29: a paged full-bleed hero of what
/// to watch tonight (`WatchingHeroPager`), the streaming app row (`QuickLinksRow`), then horizontal trays — Continue
/// Watching, New on YouTube, Up Next, Waiting for Next Season — and a link to Done at the bottom.
/// Tray headers push `StackRoute.list` for the full list; empty trays are hidden; placeholders / empty / error states
/// per §11. With a hero the scroll view runs under the status bar and
/// the navigation bar shows no title or background; without one the screen keeps the inline "Home" title.
struct HomeScreen: View {
    @Environment(ShowStore.self) private var store
    @Environment(YouTubeStore.self) private var youtube
    @Environment(SportsStore.self) private var sports
    @Environment(\.scenePhase) private var scenePhase
    /// Re-read each minute so tonight's game joins the hero 90 min before it starts and leaves when it ends.
    @State private var now = Date.now
    /// Pacific date the hero's picks are drawn for; refreshed when the app comes back so they change daily.
    @State private var heroDay = WatchingHeroSlide.day()
    @State private var showsSettings = false
    @State private var width: CGFloat = 0
    @State private var topInset: CGFloat = 0
    /// The hero has scrolled up under the bar, so the trays need the normal scroll-edge blur behind the status bar
    /// and the floating toolbar buttons.
    @State private var scrolledPastHero = false

    private var hasContent: Bool { HomeList.allCases.contains { !$0.shows(in: store.lists).isEmpty } }
    /// Hero only when the trays render (not while placeholders or the initial error are up).
    private var heroSlides: [WatchingHeroSlide] {
        guard !store.shows.isEmpty else { return [] }
        return WatchingHeroSlide.slides(lists: store.lists, day: heroDay)
    }

    var body: some View {
        let hero = heroSlides
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if !hero.isEmpty {
                    WatchingHeroPager(slides: hero, game: sports.schedule?.heroGame(now: now), now: now,
                                      width: width, topInset: topInset)
                        .padding(.bottom, WTSpacing.md)
                }
                QuickLinksRow()
                    .padding(.bottom, WTSpacing.xl)
                switch store.phase {
                case .idle, .loadingInitial:
                    if store.shows.isEmpty { PlaceholderTrays() } else { content }
                case .failedInitial(let error):
                    if store.shows.isEmpty {
                        EmptyState(kind: .error(message: error.errorDescription ?? ""),
                                   primary: { Task { await store.refresh(.manual) } },
                                   secondary: { showsSettings = true })
                            .frame(maxWidth: .infinity, minHeight: 320)
                            .padding(.horizontal, WTSpacing.lg)
                    } else {
                        content
                    }
                case .loaded:
                    content
                }
                moreLinks
                FooterStatus()
                    .padding(.horizontal, WTSpacing.lg)
            }
            .padding(.top, hero.isEmpty ? WTSpacing.sm + topInset : 0)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .ignoresSafeArea(.container, edges: .top)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.top } action: { topInset = $0 }
        .onScrollGeometryChange(for: Bool.self) { geometry in
            geometry.contentOffset.y + geometry.contentInsets.top
                > WatchingHeroPager.height(width: width, topInset: topInset) - topInset - 56
        } action: { _, past in scrolledPastHero = past }
        .refreshable {
            heroDay = WatchingHeroSlide.day()
            async let shows: Void = store.refresh(.manual)
            async let videos: Void = youtube.load()
            _ = await (shows, videos)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { heroDay = WatchingHeroSlide.day() }
        }
        .task { await youtube.loadIfNeeded() }
        .task { await sports.keepFresh() }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(60))
                now = .now
            }
        }
        .modifier(HomeBarChrome(showsHero: !hero.isEmpty, heroCoversTop: !scrolledPastHero))
        .navigationTitle(hero.isEmpty ? AppTab.home.title : "")
        .modifier(LibraryTitleMode(inline: true))
        .wtSubtitle(hero.isEmpty ? subtitle : Text(""))
        .toolbar { PlatformToolbarItems(context: ToolbarContext(tab: .home)) }
        .sheet(isPresented: $showsSettings) {
            NavigationStack { SettingsScreen() }
                .presentationSizing(.form)
        }
    }

    @ViewBuilder
    private var content: some View {
        if hasContent {
            ForEach(HomeList.allCases, id: \.self) { list in
                let shows = list.shows(in: store.lists)
                if !shows.isEmpty {
                    ShowTray(list: list, shows: shows)
                        .padding(.bottom, WTSpacing.xxl)
                }
                // New on YouTube sits between Continue Watching and Up Next, as on the TV.
                if list == .continueWatching, !youtube.videos.isEmpty {
                    YouTubeTray(videos: youtube.videos)
                        .padding(.bottom, WTSpacing.xxl)
                }
            }
        } else {
            EmptyState(kind: .nothingToWatch)
                .frame(maxWidth: .infinity, minHeight: 320)
                .padding(.horizontal, WTSpacing.lg)
        }
    }

    /// iPhone has no Done tab (it follows the Frame TV app's tabs), so Done lives one push away.
    private var moreLinks: some View {
        VStack(spacing: WTSpacing.sm) {
            MoreLinkRow(route: .done, title: AppTab.done.title, systemImage: AppTab.done.systemImage,
                        detail: Text(store.lists.detailSequence(for: .done).count, format: .number))
        }
        .padding(.horizontal, WTSpacing.lg)
        .padding(.bottom, WTSpacing.lg)
    }

    private var subtitle: Text {
        guard store.phase.isLoaded else { return Text("") }
        return Text(store.selectedWatcher.displayName)
    }
}

private struct MoreLinkRow: View {
    let route: StackRoute
    let title: LocalizedStringKey
    let systemImage: String
    let detail: Text?

    var body: some View {
        NavigationLink(value: route) {
            HStack(spacing: WTSpacing.md) {
                Label(title, systemImage: systemImage)
                    .font(.headline)
                Spacer(minLength: 0)
                detail?
                    .lineLimit(1)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, WTSpacing.lg)
            .padding(.vertical, WTSpacing.md)
            .background(WTColor.card, in: RoundedRectangle(cornerRadius: WTRadius.card, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Navigation-bar chrome for the two Home layouts: with a hero the bar is title-less and transparent (glass toolbar
/// buttons float over the artwork, no scroll-edge blur across the image); without one it is the normal soft edge.
private struct HomeBarChrome: ViewModifier {
    let showsHero: Bool
    /// False once the hero has scrolled away: the top edge then blurs as on other screens (kept as a value, not a
    /// branch, so the scroll view keeps its identity and position).
    var heroCoversTop = true

    func body(content: Content) -> some View {
        if showsHero {
            #if os(macOS)
            content.scrollEdgeEffectHidden(heroCoversTop, for: .top)
            #elseif os(visionOS)
            content.toolbarBackgroundVisibility(.hidden, for: .navigationBar)
            #else
            content
                .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
                .scrollEdgeEffectHidden(heroCoversTop, for: .top)
            #endif
        } else {
            content.wtSoftEdge(.top)
        }
    }
}

/// Loading state: headed trays of blank cards (§11), mirroring `PlaceholderGrid`.
private struct PlaceholderTrays: View {
    var body: some View {
        ForEach(HomeList.allCases.prefix(2), id: \.self) { list in
            VStack(alignment: .leading, spacing: WTSpacing.md) {
                ShowTrayHeader(list: list, isLink: false)
                ScrollView(.horizontal) {
                    LazyHStack(spacing: WTSpacing.md) {
                        ForEach(0..<3, id: \.self) { _ in
                            RoundedRectangle(cornerRadius: WTRadius.card, style: .continuous)
                                .fill(WTColor.card)
                                .aspectRatio(ShowTray.cardAspect, contentMode: .fit)
                                .containerRelativeFrame(.horizontal, count: ShowTray.widthDenominator, span: ShowTray.widthSpan, spacing: WTSpacing.md)
                        }
                    }
                    .padding(.horizontal, WTSpacing.lg)
                }
                .scrollDisabled(true)
            }
            .padding(.bottom, WTSpacing.xxl)
        }
        .redacted(reason: .placeholder)
        .accessibilityHidden(true)
    }
}
