import SwiftUI
import WatchTonightKit

/// "Used {n} sources" toggle revealing `Link` rows (UI-SPEC §7.2).
struct SourcesDisclosure: View {
    let sources: [ChatSource]
    @State private var isExpanded = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: WTSpacing.sm) {
            Button {
                withAnimation(WTMotion.resolved(WTMotion.layout, reduceMotion: reduceMotion)) { isExpanded.toggle() }
            } label: {
                HStack(spacing: WTSpacing.xs) {
                    Text("Used ^[\(sources.count) source](inflect: true)")
                    Image(systemName: "chevron.down")
                        .font(.caption.weight(.semibold))
                        .rotationEffect(.degrees(isExpanded ? 180 : 0))
                }
                .font(.subheadline)
                .foregroundStyle(WTColor.brand)
            }
            .buttonStyle(.plain)
            .accessibilityHint(isExpanded ? Text("Hides the sources") : Text("Shows the sources"))

            if isExpanded {
                VStack(alignment: .leading, spacing: WTSpacing.sm) {
                    ForEach(sources) { source in
                        Link(destination: source.url) {
                            Label {
                                VStack(alignment: .leading, spacing: WTSpacing.xxs) {
                                    Text(source.displayTitle)
                                        .font(.subheadline)
                                        .lineLimit(2)
                                    Text(source.host)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            } icon: {
                                Image(systemName: "book")
                                    .foregroundStyle(.secondary)
                            }
                            .multilineTextAlignment(.leading)
                        }
                        .wtLinkPointer()
                        .accessibilityLabel(Text("\(source.displayTitle), \(source.host)"))
                        .accessibilityHint("Opens in the browser")
                    }
                }
                .tint(.primary)
            }
        }
    }
}

/// A cited link (from `UIMessage.sources`).
nonisolated struct ChatSource: Identifiable, Hashable, Sendable {
    var id: String
    var url: URL
    var title: String?

    var host: String { url.host() ?? url.absoluteString }
    var displayTitle: String { title?.trimmingCharacters(in: .whitespacesAndNewlines).nonEmpty ?? host }

    static func sources(of message: UIMessage) -> [ChatSource] {
        message.sources.map { ChatSource(id: $0.id, url: $0.url, title: $0.title) }
    }
}

nonisolated private extension String {
    var nonEmpty: String? { isEmpty ? nil : self }
}
