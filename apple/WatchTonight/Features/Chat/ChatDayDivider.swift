import SwiftUI
import WatchTonightKit

/// Hairline day marker between transcript turns from different days ("Today", "Yesterday", "Aug 30"), so a
/// conversation that spans weeks stays legible. Placed before the first user message of each day.
struct ChatDayDivider: View {
    let date: Date

    var body: some View {
        TimelineView(.everyMinute) { context in
            let label = RelativeDate.dayLabel(for: date, now: context.date)
            HStack(spacing: WTSpacing.md) {
                line
                Text(label)
                    .font(WTFont.eyebrow)
                    .textCase(.uppercase)
                    .tracking(WTFont.eyebrowTracking)
                    .foregroundStyle(.tertiary)
                    .fixedSize()
                line
            }
            .padding(.vertical, WTSpacing.xs)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(label))
            .accessibilityAddTraits(.isHeader)
        }
    }

    private var line: some View {
        Rectangle()
            .fill(WTColor.border)
            .frame(height: 1)
            .frame(maxWidth: .infinity)
    }
}

extension ChatTranscriptView {
    /// Which messages open a new day: the first stamped message, then every stamped message on a later calendar day
    /// than the previous stamped one. Unstamped (legacy) messages never open a day.
    static func dayStarts(in messages: [UIMessage], calendar: Calendar = .current) -> Set<String> {
        var starts: Set<String> = []
        var previous: Date?
        for message in messages {
            guard let date = message.createdAt else { continue }
            if let previous, calendar.isDate(previous, inSameDayAs: date) { continue }
            starts.insert(message.id)
            previous = date
        }
        return starts
    }
}
