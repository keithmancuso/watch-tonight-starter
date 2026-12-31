import SwiftUI
import WatchTonightKit

/// `Menu { ShowContextMenu } label: { ellipsis.circle }` with a 44 pt hit area (UI-SPEC §4): the ••• button opens
/// the same show menu as a long press. `onRemove` overrides Remove (detail confirms it and dismisses).
struct StatusMenuButton: View {
    let show: Show
    var size: CGFloat = 44
    var sequence: [Show] = []
    var launcher: DeepLinkLauncher? = nil
    var onRemove: ((Show) -> Void)? = nil
    @Environment(ShowStore.self) private var store

    private var isPending: Bool { (store.pendingMutations[show.id] ?? 0) > 0 }

    var body: some View {
        Menu {
            ShowContextMenu(show: show, sequence: sequence, launcher: launcher, onRemove: onRemove)
        } label: {
            Image(systemName: "ellipsis.circle")
                .font(.body)
                .foregroundStyle(.secondary)
                .frame(width: size, height: size)
                .contentShape(Rectangle())
                .symbolEffect(.pulse, isActive: isPending)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .sensoryFeedback(.selection, trigger: show.effectiveStatus)
        .sensoryFeedback(.selection, trigger: show.effectiveWatcher)
        .accessibilityLabel(Text("Show actions"))
        .accessibilityValue(Text("\(show.effectiveStatus.displayName), \(show.effectiveWatcher.displayName)"))
        .accessibilityHint(Text("Opens the menu for \(show.title)"))
    }
}
