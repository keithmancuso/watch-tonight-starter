import SwiftUI
import WatchTonightKit

/// Service filter capsules (UI-SPEC §6.3): `ServiceDot` + name, toggling raw service ids in `selection`.
struct ServiceChips: View {
    @Binding var selection: Set<String>
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: WTSpacing.sm) {
                ForEach(StreamingService.known) { service in
                    let isOn = selection.contains(service.rawID)
                    Button {
                        withAnimation(WTMotion.resolved(WTMotion.press, reduceMotion: reduceMotion)) {
                            if isOn { selection.remove(service.rawID) } else { selection.insert(service.rawID) }
                        }
                    } label: {
                        HStack(spacing: WTSpacing.xs + 2) {
                            ServiceDot(service)
                            Text(service.displayName)
                                .font(.subheadline.weight(isOn ? .semibold : .regular))
                            if isOn {
                                Image(systemName: "checkmark")
                                    .font(.caption2.weight(.bold))
                            }
                        }
                        .foregroundStyle(isOn ? .primary : .secondary)
                        .padding(.horizontal, WTSpacing.md)
                        .frame(minHeight: 36)
                        .background(isOn ? AnyShapeStyle(WTColor.brand.opacity(0.22)) : AnyShapeStyle(WTColor.muted), in: Capsule())
                        .overlay {
                            if isOn { Capsule().strokeBorder(WTColor.brand, lineWidth: 1) }
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(service.displayName))
                    .accessibilityValue(Text(isOn ? "Filtering" : "Not filtering"))
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                    .accessibilityHint(Text("Toggles the \(service.displayName) filter"))
                }
                if !selection.isEmpty {
                    Button("Clear") { withAnimation(WTMotion.resolved(WTMotion.press, reduceMotion: reduceMotion)) { selection = [] } }
                        .font(.subheadline)
                        .buttonStyle(.borderless)
                        .tint(WTColor.brand)
                }
            }
            .padding(.vertical, WTSpacing.xs)
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Filter by service"))
    }
}
