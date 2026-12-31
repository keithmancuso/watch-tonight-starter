import SwiftUI
import WatchTonightKit

/// Compact vertical watcher switcher for the sidebar header (UI-SPEC §4): three rows (glyph · name) in one grouped
/// control; the selected row is filled and tinted. Replaces the segmented picker, which clipped the third segment in
/// the ~108 pt sidebar header cell; rows wrap with Dynamic Type instead of truncating.
struct WatcherRowPicker: View {
    @Binding var selection: Watcher
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: WTSpacing.xxs) {
            ForEach(Watcher.allCases) { watcher in
                row(watcher)
            }
        }
        .padding(WTSpacing.xxs)
        .background(.quaternary.opacity(0.5), in: WTRadius.shape(WTRadius.button))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Watcher"))
        .accessibilityValue(Text(selection.displayName))
    }

    private func row(_ watcher: Watcher) -> some View {
        let isSelected = watcher == selection
        return Button {
            withAnimation(WTMotion.resolved(WTMotion.reflow, reduceMotion: reduceMotion)) {
                selection = watcher
            }
        } label: {
            HStack(spacing: WTSpacing.sm) {
                Image(systemName: watcher.systemImage)
                    .foregroundStyle(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                    .frame(width: 16)
                    .accessibilityHidden(true)
                Text(watcher.displayName)
                    .fontWeight(isSelected ? .semibold : .regular)
                    .foregroundStyle(isSelected ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .font(.subheadline)
            .padding(.vertical, WTSpacing.xs + WTSpacing.xxs)
            .padding(.horizontal, WTSpacing.sm)
            .frame(maxWidth: .infinity)
            .background(isSelected ? AnyShapeStyle(.background) : AnyShapeStyle(.clear), in: WTRadius.shape(WTRadius.button - WTSpacing.xxs))
            .contentShape(WTRadius.shape(WTRadius.button - WTSpacing.xxs))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(watcher.displayName))
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
        .accessibilityHint(Text("Switches whose shows are listed"))
    }
}
