import SwiftUI
import WatchTonightKit

/// Provider-executed web search in the show companion (UI-SPEC §7.2): "Searching the web…" shimmer while in
/// flight, a quiet "Searched the web" line once done.
struct WebSearchRow: View {
    let tool: ToolInvocation

    var body: some View {
        HStack(spacing: WTSpacing.sm) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            if tool.isInFlight {
                ShimmerText("Searching the web…")
            } else {
                Text(tool.state == .outputError ? "Web search failed" : "Searched the web")
                    .foregroundStyle(.secondary)
            }
        }
        .font(.caption)
        .accessibilityElement(children: .combine)
    }
}
