import SwiftUI
import WatchTonightKit

/// Long-press menu on every poster, Done row and detail hero: Kit `ShowActionsMenu`, the same menu
/// as the iPhone, iPad and Mac apps (Watch on {Service} · Watch Trailer · Details · Star · Move to ▸ · Watcher ▸).
/// `style: .flat` lists every choice as a button for confirmation dialogs.
struct ShowContextMenu: View {
    let subject: ShowActionSubject
    var style: ShowActionsMenu<EmptyView>.Style = .menu
    var onDetails: (() -> Void)?

    @Environment(ShowStore.self) private var store
    @Environment(\.openURL) private var openURL
    @Environment(TVClaude.self) private var claude
    @Environment(TVNavigation.self) private var navigation

    init(show: Show, onDetails: (() -> Void)?) {
        self.subject = .show(show)
        self.onDetails = onDetails
    }

    init(subject: ShowActionSubject, style: ShowActionsMenu<EmptyView>.Style = .menu, onDetails: (() -> Void)? = nil) {
        self.subject = subject
        self.style = style
        self.onDetails = onDetails
    }

    var body: some View {
        ShowActionsMenu(subject, store: store, style: style, hooks: ShowMenuHooks(
            open: { show in open(DeepLinkResolver.plan(for: show)) },
            trailer: { show in open(DeepLinkResolver.trailerPlan(for: show)) },
            details: onDetails.map { details in { _ in details() } }
        ))
        if style == .menu, claude.isAvailable {
            Button("Ask Claude…", systemImage: "sparkles") {
                claude.open(subject: .show(subject.standInShow), screen: navigation.selectedTab.rawValue)
            }
        }
    }

    private func open(_ plan: DeepLinkPlan?) {
        guard let plan else { return }
        Task { _ = await DeepLinkOpener(openURL: openURL).open(plan) }
    }
}
