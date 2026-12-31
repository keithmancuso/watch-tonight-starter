import SwiftUI
import WatchTonightKit

/// Done-tab row (UI-SPEC §4): 64×36 thumb r6 · title `.body` · "{Service} · {progress}" `.caption` · status menu.
/// Swipe actions are uniform (UI-SPEC §6.2): leading full-swipe → Watching; trailing → Up Next + More.
struct DoneRow: View {
    let show: Show
    let sequence: [Show]

    @Environment(ShowStore.self) private var store
    @Environment(\.openDetail) private var openDetail
    @State private var launcher = DeepLinkLauncher()
    @State private var showsMore = false

    private var isPending: Bool { (store.pendingMutations[show.id] ?? 0) > 0 }

    var body: some View {
        HStack(spacing: WTSpacing.md) {
            Button { openDetail(show, in: sequence) } label: {
                HStack(spacing: WTSpacing.md) {
                    ShowArtwork(show: show, maxPixelSize: 160, cornerRadius: WTRadius.thumb)
                        .frame(width: 64, height: 36)
                    VStack(alignment: .leading, spacing: WTSpacing.xxs) {
                        Text(show.title)
                            .font(.body)
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        Text(subtitle)
                            .font(WTFont.meta)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            StatusMenuButton(show: show, size: 36, sequence: sequence, launcher: launcher)
                .accessibilityHidden(true)
        }
        .frame(minHeight: 56)
        .contextMenu { ShowContextMenu(show: show, sequence: sequence, launcher: launcher) }
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            Button("Watching", systemImage: "play.circle") {
                Task { await store.setStatus(.watching, for: show) }
            }
            .tint(WTColor.positive)
            .disabled(isPending)
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button("Up Next", systemImage: "text.badge.plus") {
                Task { await store.setStatus(.upNext, for: show) }
            }
            .tint(WTColor.info)
            .disabled(isPending)
            Button("More", systemImage: "ellipsis.circle") { showsMore = true }
                .tint(.gray)
        }
        .confirmationDialog(Text(show.title), isPresented: $showsMore, titleVisibility: .visible) {
            ShowActionsMenu(.show(show), store: store, style: .flat)
            Button("Cancel", role: .cancel) {}
        }
        .deepLinkFailureDialog(launcher)
        .sensoryFeedback(.selection, trigger: show.effectiveStatus)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(show.title), \(subtitle), \(show.effectiveStatus.displayName)"))
        .accessibilityAddTraits(.isButton)
        .accessibilityHint(Text("Opens details"))
        .accessibilityAction { openDetail(show, in: sequence) }
        .accessibilityActions { ShowAccessibilityActions(show: show, launcher: launcher) }
    }

    private var subtitle: String {
        if let progress = show.displayProgress {
            return "\(show.streamingService.displayName) · \(progress)"
        }
        return show.streamingService.displayName
    }
}
