import SwiftUI
import WatchTonightKit

/// Show menu (UI-SPEC §8): actions on the focused show (`focusedShow`), detail paging (`detailNavigation`) and
/// Every item stays visible and disables when its context is nil.
struct MacShowCommands: Commands {
    let dependencies: AppDependencies

    @FocusedValue(\.focusedShow) private var focusedShow
    @FocusedValue(\.detailNavigation) private var detailNavigation
    @Environment(\.openURL) private var openURL

    private var store: ShowStore { dependencies.store }
    private var show: Show? { focusedShow?.show }
    private var plan: DeepLinkPlan? { show.flatMap { DeepLinkResolver.plan(for: $0) } }
    private var trailer: DeepLinkPlan? { show.flatMap { DeepLinkResolver.trailerPlan(for: $0) } }
    private var isPending: Bool { show.map { (store.pendingMutations[$0.id] ?? 0) > 0 } ?? true }

    var body: some Commands {
        CommandMenu("Show") {
            Button(plan?.label ?? "Open in Streaming Service") {
                guard let plan else { return }
                Task { await WorkspaceOpener.open(plan, settings: dependencies.settings, openURL: openURL) }
            }
            .keyboardShortcut("o", modifiers: .command)
            .disabled(plan == nil)
            Button("Open in Browser") {
                guard let plan else { return }
                Task { await WorkspaceOpener.openInBrowser(plan, openURL: openURL) }
            }
            .keyboardShortcut("o", modifiers: [.option, .command])
            .disabled(plan?.firstWebCandidate == nil && plan?.fallback.url == nil)
            Button("Watch Trailer") {
                guard let trailer else { return }
                Task { await WorkspaceOpener.openInBrowser(trailer, openURL: openURL) }
            }
            .keyboardShortcut("t", modifiers: [.shift, .command])
            .disabled(trailer == nil)
            Button("Copy Watch Tonight Link") {
                if let show { WorkspaceOpener.copy(show.ref.webURL) }
            }
            .keyboardShortcut("c", modifiers: [.option, .command])
            .disabled(show == nil)

            Divider()
            Button(show?.effectiveIsStarred == true ? "Unstar" : (show?.isStarEligible == false ? "Star in Up Next" : "Star")) {
                guard let show else { return }
                Task {
                    if show.effectiveIsStarred { await store.setStarred(false, for: show) } else { await store.star(show) }
                }
            }
            .keyboardShortcut("s", modifiers: [.option, .command])
            .disabled(show == nil || isPending)

            Divider()
            MacStatusMenu(show: show, store: store)
            MacWatcherMenu(show: show, store: store)

            Divider()
            Button("Previous Show") { detailNavigation?.previous?() }
                .keyboardShortcut(.leftArrow, modifiers: [.option, .command])
                .disabled(detailNavigation?.previous == nil)
            Button("Next Show") { detailNavigation?.next?() }
                .keyboardShortcut(.rightArrow, modifiers: [.option, .command])
                .disabled(detailNavigation?.next == nil)
        }
    }
}

/// Show ▸ Status ▸ Watching ⌥⌘1 … Recommended ⌥⌘8 (menu order; `.recommended` only while current).
private struct MacStatusMenu: View {
    let show: Show?
    let store: ShowStore

    var body: some View {
        Menu("Status") {
            ForEach(Array(ShowStatus.menuOrder.enumerated()), id: \.element) { index, status in
                Toggle(isOn: binding(for: status)) {
                    Label(status.displayName, systemImage: status.systemImage)
                }
                .keyboardShortcut(KeyEquivalent(Character(String(index + 1))), modifiers: [.option, .command])
                .disabled(show == nil || (status == .recommended && show?.effectiveStatus != .recommended))
            }
        }
        .disabled(show == nil)
    }

    private func binding(for status: ShowStatus) -> Binding<Bool> {
        Binding(
            get: { show?.effectiveStatus == status },
            set: { on in
                guard on, let show, show.effectiveStatus != status else { return }
                Task { await store.setStatus(status, for: show) }
            }
        )
    }
}

/// Show ▸ Watcher ▸ Together / Alex / Riley.
private struct MacWatcherMenu: View {
    let show: Show?
    let store: ShowStore

    var body: some View {
        Menu("Watcher") {
            ForEach(Watcher.allCases) { watcher in
                Toggle(isOn: binding(for: watcher)) {
                    Label(watcher.displayName, systemImage: watcher.systemImage)
                }
            }
        }
        .disabled(show == nil)
    }

    private func binding(for watcher: Watcher) -> Binding<Bool> {
        Binding(
            get: { show?.effectiveWatcher == watcher },
            set: { on in
                guard on, let show, show.effectiveWatcher != watcher else { return }
                Task { await store.setWatcher(watcher, for: show) }
            }
        )
    }
}
