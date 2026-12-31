import SwiftUI
import WatchTonightKit

/// tvOS root `TabView` (UI-SPEC §9). Hosts the top-center transient notice and the screenshot launch arguments.
struct RootTabView: View {
    @Environment(ShowStore.self) private var store
    @Environment(AppSettings.self) private var settings
    @Environment(TVNavigation.self) private var navigation
    @Environment(TVNoticeCenter.self) private var notices
    @Environment(TVClaude.self) private var claude
    @FocusedValue(\.claudeSubject) private var focusedSubject
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @Environment(\.openURL) private var openURL
    @State private var deepLinks = TVDeepLinkOpener()

    var body: some View {
        @Bindable var navigation = navigation
        TabView(selection: $navigation.selectedTab) {
            Tab(TVTab.watching.title, systemImage: TVTab.watching.systemImage, value: TVTab.watching) {
                TVLibraryScreen(tab: .watching)
            }
            Tab(TVTab.sports.title, systemImage: TVTab.sports.systemImage, value: TVTab.sports) {
                TVSportsScreen()
            }
            Tab(TVTab.movies.title, systemImage: TVTab.movies.systemImage, value: TVTab.movies) {
                TVMoviesScreen()
            }
            Tab(TVTab.news.title, systemImage: TVTab.news.systemImage, value: TVTab.news) {
                TVNewsTab()
            }
            Tab(TVTab.next.title, systemImage: TVTab.next.systemImage, value: TVTab.next) {
                TVLibraryScreen(tab: .next)
            }
            Tab(value: TVTab.profile) {
                TVProfileScreen()
            } label: {
                Image(systemName: settings.selectedWatcher.systemImage)
                    .accessibilityLabel("Who's watching, currently \(settings.selectedWatcher.displayName)")
            }
        }
        .overlay(alignment: .top) { noticeOverlay }
        .claudeBarHost(inCover: false)
        .background { PlayPauseHold { openClaude() } }
        .onChange(of: focusedSubject) { _, subject in
            if let subject { claude.retarget(subject, screen: navigation.selectedTab.rawValue) }
        }
        .wtWindowCanvas()
        .task { await store.start() }
        .onChange(of: store.phase.isLoaded, initial: true) { _, loaded in
            guard loaded else { return }
            // Watching is the default tab at launch; a launch argument may have chosen another one already.
            navigation.didPickLaunchTab = true
            openScreenshotDetailIfRequested()
            openRoutedShowIfPossible()
            openScreenshotClaudeIfRequested()
        }
        .onOpenURL { handle($0) }
        .tvDeepLinkFailureDialog(deepLinks)
        .onChange(of: store.lastEvent?.id) { _, _ in
            notices.handle(store.lastEvent, holdForVoiceOver: voiceOverEnabled)
        }
        .sceneActivityReporter(store: store)
    }

    @ViewBuilder
    private var noticeOverlay: some View {
        if let notice = notices.current {
            TransientNoticeView(
                notice: notice,
                onRetry: notice.retry.map { retry in { notices.dismiss(); Task { await store.retry(retry) } } },
                onDismiss: { notices.dismiss() }
            )
            .padding(.top, TVLayout.noticeTop)
            .transition(.move(edge: .top).combined(with: .opacity))
            .animation(TVMotion.notice, value: notice.id)
        }
    }

    /// Play/Pause held: open the Ask Claude bar about the highlighted tile, or pull focus back to it if it is open.
    private func openClaude() {
        if claude.isOpen {
            claude.refocus()
        } else {
            claude.open(subject: focusedSubject, screen: navigation.selectedTab.rawValue)
        }
    }

    /// Custom-scheme and web URLs (Kit `AppRoute`): tabs switch immediately; shows wait for the store (D34).
    private func handle(_ url: URL) {
        guard let route = AppRoute(url: url) else { return }
        switch route {
        case .tab(let name):
            switch name {
            case "watching", "home": navigation.selectedTab = .watching
            case "next": navigation.selectedTab = .next
            case "sports": navigation.selectedTab = .sports
            case "movies": navigation.selectedTab = .movies
            case "news": navigation.selectedTab = .news
            default: break
            }
        case .show(let ref):
            let play = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?
                .contains { $0.name == "play" && $0.value == "1" } ?? false
            navigation.routedShow = TVNavigation.RoutedShow(ref: ref, play: play)
            openRoutedShowIfPossible()
        }
    }

    private func openRoutedShowIfPossible() {
        guard let routed = navigation.routedShow else { return }
        guard let show = store.show(withID: routed.ref.id) else {
            // Not loaded yet (cold start from Top Shelf): try again when the store finishes; drop it if it never appears.
            if store.phase.isLoaded { navigation.routedShow = nil }
            return
        }
        navigation.routedShow = nil
        if routed.play {
            deepLinks.openShow(show, openURL: openURL)
            return
        }
        let listTab = show.effectiveStatus.listTab
        let sequence = store.lists.detailSequence(for: listTab)
        navigation.openDetail(TVDetailRoute(shows: sequence.contains(show) ? sequence : [show], current: show),
                              on: TVTab(listTab: listTab))
    }

    private func openScreenshotClaudeIfRequested() {
        guard TVLaunchArguments.opensClaude else { return }
        Task {
            try? await Task.sleep(for: .seconds(2))
            openClaude()
            if let text = TVLaunchArguments.claudeScreenshotText { await claude.send(text) }
        }
    }

    private func openScreenshotDetailIfRequested() {
        guard let id = TVLaunchArguments.screenshotDetailID, let show = store.show(withID: id) else { return }
        let tab = TVTab(listTab: show.effectiveStatus.listTab)
        let sequence = store.lists.detailSequence(for: show.effectiveStatus.listTab)
        navigation.openDetail(TVDetailRoute(shows: sequence.isEmpty ? [show] : sequence, current: show), on: tab)
    }
}
