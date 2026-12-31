import SwiftUI
import WatchTonightKit

/// Compact row (UI-SPEC §4): 96×54 thumb, title 2 lines, `ServiceLabel · progress`, trailing status menu.
/// Used by Search/Browse and by grids at accessibility text sizes.
struct ShowRowView: View {
    let show: Show
    var sequence: [Show] = []
    var showsStatus = false

    @Environment(\.openDetail) private var openDetail
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var launcher = DeepLinkLauncher()

    var body: some View {
        HStack(spacing: WTSpacing.md) {
            Button { openDetail(show, in: sequence) } label: {
                HStack(alignment: .center, spacing: WTSpacing.md) {
                    ShowArtwork(show: show, maxPixelSize: 240, cornerRadius: WTRadius.thumb)
                        .frame(width: 96, height: 54)
                    VStack(alignment: .leading, spacing: WTSpacing.xs) {
                        Text(show.title)
                            .font(.body.weight(.medium))
                            .foregroundStyle(.primary)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                        HStack(spacing: WTSpacing.xs + 2) {
                            ServiceLabel(show)
                            if let progress = show.cardCaption {
                                Text("·").foregroundStyle(.tertiary)
                                Text(progress).lineLimit(1)
                            }
                        }
                        .font(WTFont.meta)
                        .foregroundStyle(.secondary)
                        if showsStatus {
                            StatusLabel(show.effectiveStatus)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .contextMenu { ShowContextMenu(show: show, sequence: sequence, launcher: launcher) }
            StatusMenuButton(show: show, sequence: sequence, launcher: launcher)
                .accessibilityHidden(true)
        }
        .frame(minHeight: 64)
        .deepLinkFailureDialog(launcher)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: accessibilityLabel))
        .accessibilityAddTraits(.isButton)
        .accessibilityHint(Text("Opens details"))
        .accessibilityAction { openDetail(show, in: sequence) }
        .accessibilityActions { ShowAccessibilityActions(show: show, launcher: launcher) }
    }

    private var accessibilityLabel: String {
        var parts = [show.title, show.streamingService.displayName]
        if let caption = show.cardCaptionSpoken { parts.append(caption) }
        if showsStatus { parts.append(show.effectiveStatus.displayName) }
        if show.effectiveIsStarred { parts.append("Starred") }
        return parts.joined(separator: ", ")
    }
}
