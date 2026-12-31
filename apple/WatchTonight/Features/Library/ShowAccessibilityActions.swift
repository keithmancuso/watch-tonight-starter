import SwiftUI
import WatchTonightKit

/// VoiceOver custom actions for composite show elements (UI-SPEC §4.1): Star/Unstar, Mark {status},
/// Assign to {watcher}, Open in {Service}, Watch trailer. Used inside `.accessibilityActions { }`.
struct ShowAccessibilityActions: View {
    let show: Show
    var includeStar = true
    var launcher: DeepLinkLauncher?

    @Environment(ShowStore.self) private var store
    @Environment(\.openURL) private var openURL

    private var statuses: [ShowStatus] {
        ShowStatus.actionMenuOrder.filter { $0 != show.effectiveStatus }
    }

    var body: some View {
        if includeStar {
            Button(show.effectiveIsStarred ? "Unstar" : (show.isStarEligible ? "Star" : "Star in Up Next")) {
                Task {
                    if show.effectiveIsStarred { await store.setStarred(false, for: show) } else { await store.star(show) }
                }
            }
        }
        ForEach(statuses) { status in
            Button("Move to \(status.menuName)") {
                Task { await store.setStatus(status, for: show) }
            }
        }
        ForEach(Watcher.allCases.filter { $0 != show.effectiveWatcher }) { watcher in
            Button("Assign to \(watcher.displayName)") {
                Task { await store.setWatcher(watcher, for: show) }
            }
        }
        if let plan = DeepLinkResolver.plan(for: show) {
            Button(plan.label) { Task { await open(plan) } }
        }
        if let trailer = DeepLinkResolver.trailerPlan(for: show) {
            Button("Watch trailer") { Task { await open(trailer) } }
        }
    }

    private func open(_ plan: DeepLinkPlan) async {
        if let launcher {
            await launcher.open(plan, openURL: openURL)
        } else {
            _ = await DeepLinkOpener(openURL: openURL).open(plan)
        }
    }
}
