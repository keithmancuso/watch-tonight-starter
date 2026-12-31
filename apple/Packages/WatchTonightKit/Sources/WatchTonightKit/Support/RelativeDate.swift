import Foundation

/// "Just now" / "2 hours ago" helpers shared by footers, subtitles, and Settings.
public enum RelativeDate {
    /// Dates younger than this read "Just now".
    public static let justNowThreshold: TimeInterval = 60

    public static func text(for date: Date, now: Date = .now, locale: Locale = .current) -> String {
        if now.timeIntervalSince(date) < justNowThreshold { return "Just now" }
        let style = Date.AnchoredRelativeFormatStyle(anchor: now, presentation: .named, unitsStyle: .abbreviated, locale: locale)
        return date.formatted(style)
    }

    /// "Updated 2h ago" (prefix + relative text, lowercase "just now" when young).
    public static func prefixed(_ prefix: String, date: Date, now: Date = .now, locale: Locale = .current) -> String {
        let relative = text(for: date, now: now, locale: locale)
        let body = relative == "Just now" ? "just now" : relative
        return "\(prefix) \(body)"
    }

    /// Day label for transcript dividers: "Today", "Yesterday", "Aug 30", or "Aug 30, 2025" outside the current year.
    public static func dayLabel(for date: Date, now: Date = .now, calendar: Calendar = .current, locale: Locale = .current) -> String {
        if calendar.isDate(date, inSameDayAs: now) { return "Today" }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now), calendar.isDate(date, inSameDayAs: yesterday) {
            return "Yesterday"
        }
        let sameYear = calendar.component(.year, from: date) == calendar.component(.year, from: now)
        let style = Date.FormatStyle(locale: locale, calendar: calendar).month(.abbreviated).day()
        return date.formatted(sameYear ? style : style.year())
    }

    public static func isOlder(_ date: Date?, than interval: TimeInterval, now: Date = .now) -> Bool {
        guard let date else { return false }
        return now.timeIntervalSince(date) > interval
    }
}
