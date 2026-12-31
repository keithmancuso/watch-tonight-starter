import Foundation
import Testing
@testable import WatchTonightKit

@Suite("NextEpisodeFormatter")
struct NextEpisodeFormatterTests {
    let locale = Locale(identifier: "en_US")
    var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "America/New_York")!
        cal.locale = Locale(identifier: "en_US")
        return cal
    }
    /// 2026-09-01 at 22:30 New York (UTC would already be Sep 2 — guards against time-zone drift).
    var now: Date {
        calendar.date(from: DateComponents(year: 2026, month: 9, day: 1, hour: 22, minute: 30))!
    }

    @Test func relativeRule() {
        #expect(NextEpisodeFormatter.relative(airDate: "2026-09-01", now: now, calendar: calendar, locale: locale) == "Today")
        #expect(NextEpisodeFormatter.relative(airDate: "2026-09-02", now: now, calendar: calendar, locale: locale) == "Tomorrow")
        #expect(NextEpisodeFormatter.relative(airDate: "2026-09-04", now: now, calendar: calendar, locale: locale) == "Fri")
        #expect(NextEpisodeFormatter.relative(airDate: "2026-09-07", now: now, calendar: calendar, locale: locale) == "Mon")
        #expect(NextEpisodeFormatter.relative(airDate: "2026-09-08", now: now, calendar: calendar, locale: locale) == "Sep 8")
        #expect(NextEpisodeFormatter.relative(airDate: "2027-01-15", now: now, calendar: calendar, locale: locale) == "Jan 15, 2027")
        #expect(NextEpisodeFormatter.relative(airDate: "2026-08-20", now: now, calendar: calendar, locale: locale) == "Aug 20")
        #expect(NextEpisodeFormatter.relative(airDate: nil, now: now, calendar: calendar, locale: locale) == nil)
        #expect(NextEpisodeFormatter.relative(airDate: "soon", now: now, calendar: calendar, locale: locale) == nil)
    }

    @Test func summaryRule() {
        #expect(NextEpisodeFormatter.summary(code: "S2 E2", airDate: "2026-09-04", now: now, calendar: calendar, locale: locale) == "Next: S2 E2 · Sep 4")
        #expect(NextEpisodeFormatter.summary(code: "S4 E1", airDate: "2027-01-15", now: now, calendar: calendar, locale: locale) == "Next: S4 E1 · Jan 15, 2027")
        #expect(NextEpisodeFormatter.summary(code: "S2 E6", airDate: nil, now: now, calendar: calendar, locale: locale) == "Next: S2 E6")
        #expect(NextEpisodeFormatter.summary(code: nil, airDate: "2026-12-25", now: now, calendar: calendar, locale: locale) == "Next: Dec 25")
        #expect(NextEpisodeFormatter.summary(code: "", airDate: "", now: now, calendar: calendar, locale: locale) == nil)
        #expect(NextEpisodeFormatter.summary(code: nil, airDate: "TBA", now: now, calendar: calendar, locale: locale) == "Next: TBA")
    }

    @Test func returningSummaryShowsDateAndSeason() {
        #expect(NextEpisodeFormatter.summary(code: "S3 E1", airDate: "2026-09-04", returning: true, now: now, calendar: calendar, locale: locale) == "Returns Sep 4 · Season 3")
        #expect(NextEpisodeFormatter.summary(code: nil, airDate: "2027-01-15", returning: true, now: now, calendar: calendar, locale: locale) == "Returns Jan 15, 2027")
        // No date: the season from the code ("S5 · Confirmed" is how the scraper stores it).
        #expect(NextEpisodeFormatter.summary(code: "S5 · Confirmed", airDate: nil, returning: true, now: now, calendar: calendar, locale: locale) == "Season 5 confirmed · No date yet")
        #expect(NextEpisodeFormatter.summary(code: "Unknown", airDate: nil, returning: true, now: now, calendar: calendar, locale: locale) == "No return news yet")
        #expect(NextEpisodeFormatter.summary(code: nil, airDate: nil, returning: true, now: now, calendar: calendar, locale: locale) == "No return news yet")
        #expect(Show.make("w", status: .waitingForNextSeason, airDate: "2026-11-05").nextEpisodeSummary?.hasPrefix("Returns ") == true)
    }

    @Test func parseDateIsUTCMidnight() throws {
        let date = try #require(NextEpisodeFormatter.parseDate("2026-09-04"))
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(secondsFromGMT: 0)!
        let parts = utc.dateComponents([.year, .month, .day, .hour], from: date)
        #expect(parts.year == 2026 && parts.month == 9 && parts.day == 4 && parts.hour == 0)
        #expect(NextEpisodeFormatter.parseDate("2026-13-01") == nil)
        #expect(NextEpisodeFormatter.parseDate("") == nil)
    }

    /// F26: impossible calendar dates are rejected rather than rolled forward (2026-02-30 → Mar 2).
    @Test func impossibleDatesAreRejected() {
        #expect(NextEpisodeFormatter.parseDate("2026-02-30") == nil)
        #expect(NextEpisodeFormatter.parseDate("2026-04-31") == nil)
        #expect(NextEpisodeFormatter.parseDate("2023-02-29") == nil)
        #expect(NextEpisodeFormatter.parseDate("2024-02-29") != nil)            // leap day is valid
        #expect(NextEpisodeFormatter.relative(airDate: "2026-02-30", now: now, calendar: calendar, locale: locale) == nil)
        #expect(NextEpisodeFormatter.summary(code: nil, airDate: "2026-02-30", now: now, calendar: calendar, locale: locale) == "Next: 2026-02-30")
    }

    @Test func relativeDateHelpers() {
        let base = Date(timeIntervalSince1970: 1_800_000_000)
        #expect(RelativeDate.text(for: base, now: base.addingTimeInterval(30), locale: locale) == "Just now")
        #expect(RelativeDate.prefixed("Updated", date: base, now: base.addingTimeInterval(10), locale: locale) == "Updated just now")
        #expect(RelativeDate.text(for: base, now: base.addingTimeInterval(7_200), locale: locale).contains("2"))
        #expect(RelativeDate.isOlder(base, than: 3_600, now: base.addingTimeInterval(7_200)))
        #expect(!RelativeDate.isOlder(nil, than: 0, now: base))
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let noon = Date(timeIntervalSince1970: 1_756_987_200)   // 2025-09-04 12:00 UTC
        #expect(RelativeDate.dayLabel(for: noon, now: noon, calendar: calendar, locale: locale) == "Today")
        #expect(RelativeDate.dayLabel(for: noon.addingTimeInterval(-86_400), now: noon, calendar: calendar, locale: locale) == "Yesterday")
        #expect(RelativeDate.dayLabel(for: noon.addingTimeInterval(-5 * 86_400), now: noon, calendar: calendar, locale: locale) == "Aug 30")
        #expect(RelativeDate.dayLabel(for: noon.addingTimeInterval(-400 * 86_400), now: noon, calendar: calendar, locale: locale) == "Jul 31, 2024")
        #expect(Formatting.milliseconds(184) == "184 ms")
        #expect(Formatting.milliseconds(1_250) == "1.2 s")
        #expect(Formatting.showCount(1) == "1 show")
    }
}
