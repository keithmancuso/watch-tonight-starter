import SwiftUI
import WatchTonightKit

/// 400×400 profile tile: `wt.card` rounded rect + circle glyph; brand ring + checkmark when selected.
struct WatcherTile: View {
    let watcher: Watcher
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack(alignment: .topTrailing) {
                VStack(spacing: WTSpacing.xxl) {
                    Image(systemName: watcher.systemImage)
                        .font(.system(size: 120, weight: .medium))
                        .foregroundStyle(isSelected ? WTColor.brand : Color.secondary)
                        .frame(width: 200, height: 200)
                        .background(WTColor.muted, in: Circle())
                    Text(watcher.displayName)
                        .font(.title3.weight(.semibold))
                }
                .frame(width: TVLayout.watcherTile, height: TVLayout.watcherTile)
                .background(WTColor.card)
                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.title3)
                        .foregroundStyle(.white, WTColor.brand)
                        .padding(WTSpacing.xl)
                }
            }
            .overlay {
                if isSelected {
                    RoundedRectangle(cornerRadius: TVLayout.cardRadius, style: .continuous)
                        .strokeBorder(WTColor.brand, lineWidth: 6)
                }
            }
        }
        .buttonStyle(.card)
        .accessibilityLabel(Text(verbatim: watcher.displayName))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityHint(Text("Switches the watcher"))
    }
}
