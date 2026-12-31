import SwiftUI
import WatchTonightKit

/// "Thinking…"-style status text with a sweeping highlight (UI-SPEC §7.2). Reduce Motion → static secondary
/// text with a mini progress indicator.
struct ShimmerText: View {
    let text: LocalizedStringKey
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(_ text: LocalizedStringKey) {
        self.text = text
    }

    var body: some View {
        Group {
            if reduceMotion {
                HStack(spacing: WTSpacing.sm) {
                    Text(text).foregroundStyle(.secondary)
                    ProgressView().controlSize(.mini)
                }
            } else {
                Text(text)
                    .foregroundStyle(.secondary)
                    .phaseAnimator([false, true]) { content, phase in
                        content.overlay {
                            GeometryReader { geometry in
                                LinearGradient(
                                    colors: [.clear, .primary.opacity(0.85), .clear],
                                    startPoint: .leading, endPoint: .trailing
                                )
                                .frame(width: geometry.size.width * 0.6)
                                .offset(x: phase ? geometry.size.width : -geometry.size.width * 0.6)
                            }
                            .mask { Text(text) }
                        }
                    } animation: { _ in
                        .linear(duration: 1.6)
                    }
            }
        }
        .accessibilityLabel(Text(text))
    }
}
