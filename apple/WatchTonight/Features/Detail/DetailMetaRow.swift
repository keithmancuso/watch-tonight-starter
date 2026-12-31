import SwiftUI
import WatchTonightKit

/// Meta row (UI-SPEC §6.5 item 2): "{progress} · {Watcher} · {Status}" · `StarBadge` 32 · Open in {Service} ·
/// status menu (with "Delete Show…", confirmed here; a successful delete dismisses the detail).
/// `ViewThatFits` wraps to two lines on narrow widths.
struct DetailMetaRow: View {
    let show: Show
    let launcher: DeepLinkLauncher

    @Environment(ShowStore.self) private var store
    @Environment(\.openURL) private var openURL
    @Environment(\.dismiss) private var dismiss
    @State private var confirmingDelete = false

    private var isPending: Bool { (store.pendingMutations[show.id] ?? 0) > 0 }
    private var plan: DeepLinkPlan? { DeepLinkResolver.plan(for: show) }

    private var metaText: String {
        var parts: [String] = []
        if let progress = show.nextEpisodeSummary ?? show.displayProgress { parts.append(progress) }
        if let ratings = show.ratingsSummary { parts.append(ratings) }
        parts.append(show.effectiveWatcher.displayName)
        parts.append(show.effectiveStatus.displayName)
        return parts.joined(separator: " · ")
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: WTSpacing.md) {
                meta
                Spacer(minLength: WTSpacing.lg)
                controls
            }
            VStack(alignment: .leading, spacing: WTSpacing.md) {
                meta
                HStack(spacing: WTSpacing.md) {
                    controls
                    Spacer(minLength: 0)
                }
            }
        }
        .sensoryFeedback(.impact(flexibility: .soft), trigger: show.effectiveIsStarred)
        .confirmationDialog("Delete “\(show.title)”?", isPresented: $confirmingDelete, titleVisibility: .visible) {
            Button("Delete Show", role: .destructive) {
                Task {
                    if await store.delete(show) { dismiss() }
                }
            }
        } message: {
            Text("This removes the show and its progress from Watch Tonight. The next scrape adds it back if it is still in your \(show.streamingService.displayName) continue-watching list.")
        }
    }

    private var meta: some View {
        Text(metaText)
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .lineLimit(2)
            .accessibilityLabel(Text(verbatim: "\(show.progressSpoken), \(show.effectiveWatcher.displayName), \(show.effectiveStatus.displayName)"))
    }

    @ViewBuilder
    private var controls: some View {
        // Always offered: starring a Done or Waiting show moves it to Up Next.
        StarBadge(isStarred: show.effectiveIsStarred, isUpdating: isPending, size: 32, action: handleStar)
        if let plan {
            Button(plan.label, systemImage: "arrow.up.forward.app") {
                Task { await launcher.open(plan, openURL: openURL) }
            }
            .buttonStyle(.borderedProminent)
            .help(Text(plan.candidates.first?.host() ?? plan.label))
            .accessibilityHint(Text(plan.opensShowDirectly ? "Opens the show in \(plan.service.appName)" : "Opens \(plan.service.appName)"))
        }
        StatusMenuButton(show: show, size: 36, launcher: launcher) { _ in confirmingDelete = true }
    }

    private func handleStar(_ request: StarBadge.Request) {
        switch request {
        case .star: Task { await store.star(show) }
        case .unstar: Task { await store.setStarred(false, for: show) }
        }
    }
}
