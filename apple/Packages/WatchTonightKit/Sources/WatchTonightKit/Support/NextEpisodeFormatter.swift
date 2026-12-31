import Foundation

/// Formats `nextEpisodeAirDate` (yyyy-MM-dd) + `nextEpisodeCode` ("S2 E6").
///
/// The air date is a calendar date, so it is compared and rendered by its year/month/day components
/// (never shifted by the local time zone — the web's `new Date("2026-09-04")` off-by-one is not replicated).
public enum NextEpisodeFormatter {
    /// Parses yyyy-MM-dd as a UTC instant (midnight).
    public static func parseDate(_ raw: String?) -> Date? {
        guard let components = dateComponents(raw) else { return nil }
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(secondsFromGMT: 0)!
        return utc.date(from: components)
    }

    /// Web `formatNextEpisode`: "Next: S2 E6 · May 20" / "Next: Sep 4, 2027" / "Next: S2 E6".
    /// `returning` (Waiting for Next Season) gives `returnLine`: "Returns Sep 4 · Season 3", never nil.
    public static func summary(
        code: String?,
        airDate: String?,
        returning: Bool = false,
        now: Date = .now,
        calendar: Calendar = .current,
        locale: Locale = .current
    ) -> String? {
        if returning { return returnLine(code: code, airDate: airDate, now: now, calendar: calendar, locale: locale) }
        var parts: [String] = []
        if !returning, let code, !code.isEmpty { parts.append(code) }
        if let airDate, !airDate.isEmpty {
            parts.append(absolute(airDate: airDate, now: now, calendar: calendar, locale: locale) ?? airDate)
        }
        guard !parts.isEmpty else { return nil }
        return "Next: " + parts.joined(separator: " · ")
    }

    /// Season number from `nextEpisodeCode`: "S6 E1" / "S5 · Confirmed" → 6 / 5; "Unknown" → nil.
    public static func season(code: String?) -> Int? {
        guard let code = code?.trimmingCharacters(in: .whitespaces), code.first == "S" || code.first == "s" else { return nil }
        return Int(code.dropFirst().prefix(while: \.isNumber))
    }

    /// Waiting for Next Season always gets a line (same wording as the Frame's `WT.returnLine`):
    /// "Returns Mar 17, 2027 · Season 2", "Season 5 confirmed · No date yet", or "No return news yet".
    /// Most of these shows carry only the season in `nextEpisodeCode` ("S5 · Confirmed"), with no air date.
    public static func returnLine(
        code: String?,
        airDate: String?,
        now: Date = .now,
        calendar: Calendar = .current,
        locale: Locale = .current
    ) -> String {
        let seasonNumber = Self.season(code: code)
        if let airDate, !airDate.isEmpty {
            let day = absolute(airDate: airDate, now: now, calendar: calendar, locale: locale) ?? airDate
            return "Returns " + day + (seasonNumber.map { " · Season \($0)" } ?? "")
        }
        if let seasonNumber { return "Season \(seasonNumber) confirmed · No date yet" }
        return "No return news yet"
    }

    /// "Today" / "Tomorrow" / weekday ("Thu") within the next six days / "Sep 4" (with year when not this year).
    public static func relative(
        airDate: String?,
        now: Date = .now,
        calendar: Calendar = .current,
        locale: Locale = .current
    ) -> String? {
        guard let airDate, let components = dateComponents(airDate) else { return nil }
        var local = calendar
        local.locale = locale
        guard let target = local.date(from: components) else { return airDate }
        let today = local.startOfDay(for: now)
        let days = local.dateComponents([.day], from: today, to: local.startOfDay(for: target)).day ?? 0
        switch days {
        case 0: return "Today"
        case 1: return "Tomorrow"
        case 2...6: return target.formatted(Date.FormatStyle(locale: locale, calendar: local, timeZone: local.timeZone).weekday(.abbreviated))
        default: return absolute(airDate: airDate, now: now, calendar: calendar, locale: locale)
        }
    }

    /// "Sep 4" or "Sep 4, 2027".
    public static func absolute(
        airDate: String,
        now: Date = .now,
        calendar: Calendar = .current,
        locale: Locale = .current
    ) -> String? {
        guard let components = dateComponents(airDate), let year = components.year else { return nil }
        var local = calendar
        local.locale = locale
        guard let target = local.date(from: components) else { return nil }
        var style = Date.FormatStyle(locale: locale, calendar: local, timeZone: local.timeZone).month(.abbreviated).day()
        if year != local.component(.year, from: now) { style = style.year() }
        return target.formatted(style)
    }

    /// Rejects impossible dates (2026-02-30) by requiring the components to round-trip through the calendar.
    static func dateComponents(_ raw: String?) -> DateComponents? {
        guard let raw = raw?.trimmingCharacters(in: .whitespaces), !raw.isEmpty else { return nil }
        let parts = raw.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3,
              let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2]),
              (1...12).contains(month), (1...31).contains(day) else { return nil }
        let components = DateComponents(year: year, month: month, day: day)
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(secondsFromGMT: 0)!
        guard let date = utc.date(from: components) else { return nil }
        let back = utc.dateComponents([.year, .month, .day], from: date)
        guard back.year == year, back.month == month, back.day == day else { return nil }
        return components
    }
}
