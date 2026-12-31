import SwiftUI
import WatchTonightKit

/// Top-level `TabView` (UI-SPEC §2): Search (system role), then by width class — compact (iPhone, matching the Frame
/// TV app since 2026-12-29): Watching (hero, app links, trays, with a Done link at the bottom) · Sports ·
/// Movies · News; regular: Watching · Sports ·
/// Movies · News · Next · Done · Chat — plus a sidebar-only "Services" section. Chat is hidden on compact width, where the bottom accessory takes over.
struct RootTabView: View {
    @Environment(ShowStore.self) private var store
    @Environment(AppSettings.self) private var settings
    @Environment(AppRouter.self) private var router
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @SceneStorage("selectedTab") private var selection: RootSelection = .tab(.watching)
    @State private var notices = NoticeCenter()
    @State private var pendingDetail: PendingDetail?

    private var isCompact: Bool { PhoneLayout.isCompact(sizeClass) }
    private var chatAvailable: Bool { settings.webAppURL != nil && settings.chatEnabled }
    private var showsChatTab: Bool { chatAvailable && !isCompact }

    private var availableTabs: Set<AppTab> {
        var tabs = Set(AppTab.primaryTabs(compact: isCompact))
        tabs.insert(.search)
        if showsChatTab { tabs.insert(.chat) }
        return tabs
    }

    var body: some View {
        TabView(selection: $selection) {
            Tab(value: RootSelection.tab(.search), role: .search) {
                DestinationStack(selection: .tab(.search)) { SearchScreen() }
            }
            .customizationID(AppTab.search.customizationID)

            if isCompact {
                // iPhone, laid out like the Frame TV app (2026-12-29): Watching · Sports · Movies · News.
                primaryTab(.home) { HomeScreen() }
                primaryTab(.sports) { SportsScreen() }
                primaryTab(.movies) { MoviesScreen() }
                primaryTab(.news) { NewsHomeScreen() }
            } else {
                primaryTab(.watching) { WatchingScreen() }
                primaryTab(.sports) { SportsScreen() }
                primaryTab(.movies) { MoviesScreen() }
                primaryTab(.news) { NewsScreen() }
                primaryTab(.next) { NextScreen() }
                primaryTab(.done) { DoneScreen() }
            }
            if showsChatTab {
                primaryTab(.chat) { AgentChatScreen() }
            }

            if !isCompact {
                // Sidebar-only services; omitted on compact width where `.sidebarOnly` still counts toward "More".
                TabSection("Services") {
                    ForEach(StreamingService.known) { service in
                        Tab(service.displayName, systemImage: "tv", value: RootSelection.service(service)) {
                            DestinationStack(selection: .service(service)) { ServiceScreen(service: service) }
                        }
                        .customizationID("wt.tab.service.\(service.rawID)")
                    }
                }
                .tabPlacement(.sidebarOnly)
            }
        }
        .tabViewStyle(.sidebarAdaptable)
        .tabViewSidebarHeader { WatcherSidebarCard() }
        .tabViewSidebarBottomBar { SidebarBottomBar() }
        .modifier(TransientNoticeHost(center: notices))
        .environment(notices)
        .environment(\.pendingDetail, pendingDetail)
        .focusedSceneValue(\.sceneActions, SceneActions(
            selectTab: { tab in select(tab) },
            availableTabs: availableTabs,
            refresh: { Task { await store.refresh(.manual) } }
        ))
        .animation(WTMotion.resolved(WTMotion.reflow, reduceMotion: reduceMotion), value: store.selectedWatcher)
        .onChange(of: isCompact, initial: true) { _, compact in
            // Fold Watching/Next into Home (and drop Chat) when the window becomes compact; unfold on regular.
            if let tab = selection.tab {
                if compact, tab == .chat { selection = .tab(.home) } else { selection = .tab(tab.resolved(compact: compact)) }
            }
        }
        .onChange(of: router.generation, initial: true) { _, _ in
            if let tab = router.consumePendingTab() { select(tab) }
            if let ref = router.consumePendingShow() { openRoutedShow(ref) }
        }
        .onChange(of: store.lastEvent) { _, event in
            notices.handle(event, store: store)
        }
    }

    /// Selects `tab` folded/unfolded for the current width; Chat is ignored where it has no tab.
    private func select(_ tab: AppTab) {
        let resolved = tab.resolved(compact: isCompact)
        guard availableTabs.contains(resolved) else { return }
        selection = .tab(resolved)
    }

    /// Deep-linked show: switch to the tab that lists it and ask that tab's stack to present it (UI-SPEC §2).
    private func openRoutedShow(_ ref: ShowRef) {
        let show = store.show(withID: ref.id)
        let listTab = show?.effectiveStatus.listTab ?? .watching
        let tab = AppTab(listTab: listTab).resolved(compact: isCompact)
        let sequence = show.map { store.lists.detailSequence(for: listTab).contains($0) ? store.lists.detailSequence(for: listTab) : [$0] } ?? []
        if availableTabs.contains(tab) { selection = .tab(tab) }
        let pending = PendingDetail(tab: tab, request: DetailRequest(list: sequence.isEmpty ? [ref.id] : sequence.map(\.id), current: ref.id))
        pendingDetail = pending
        Task {   // one-shot: a stack recreated later must not re-present it
            try? await Task.sleep(for: .seconds(3))
            if pendingDetail?.id == pending.id { pendingDetail = nil }
        }
    }

    private func primaryTab<Content: View>(_ tab: AppTab, @ViewBuilder content: @escaping () -> Content) -> some TabContent<RootSelection> {
        Tab(value: RootSelection.tab(tab)) {
            DestinationStack(selection: .tab(tab), root: content)
        } label: {
            Label { Text(tab.title) } icon: { tab.icon }
        }
        .customizationID(tab.customizationID)
        // SPEC-DEVIATION: `.customizationBehavior(.disabled, for: .sidebar, .tabBar)` is unavailable on macOS;
        // tab customization persistence is P2 and left off so the shared root compiles on every destination.
    }
}
