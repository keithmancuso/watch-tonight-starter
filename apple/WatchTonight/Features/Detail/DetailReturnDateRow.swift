import SwiftUI
import WatchTonightKit

/// Waiting for Next Season only: the season's return date, set or changed by hand in a popover. The backend also
/// fills it from TVMaze when a premiere is announced; a hand-set date is never overwritten.
/// The picker runs in UTC so yyyy-MM-dd round-trips without a time-zone shift (`NextEpisodeFormatter.parseDate`).
struct DetailReturnDateRow: View {
    let show: Show

    @Environment(ShowStore.self) private var store
    @State private var editing = false
    @State private var draft = Date.now

    private var isPending: Bool { (store.pendingMutations[show.id] ?? 0) > 0 }

    private static let utc: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }()

    /// The date itself is already in the meta row above ("Returns Thu, Nov 5").
    private var label: String { show.nextEpisodeDate == nil ? "Set Return Date" : "Change Return Date" }

    var body: some View {
        HStack(spacing: WTSpacing.sm) {
            Button(label, systemImage: "calendar") {
                draft = show.nextEpisodeDate ?? Self.utcMidnight(of: .now)
                editing = true
            }
            .buttonStyle(.bordered)
            .disabled(isPending)
            .popover(isPresented: $editing) { editor }
            if show.nextEpisodeDate == nil {
                Text("Not announced yet")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var editor: some View {
        VStack(alignment: .leading, spacing: WTSpacing.md) {
            DatePicker("Return date", selection: $draft, displayedComponents: .date)
                .datePickerStyle(.graphical)
                .labelsHidden()
                .environment(\.calendar, Self.utc)
                .environment(\.timeZone, Self.utc.timeZone)
            HStack {
                if show.nextEpisodeDate != nil {
                    Button("Clear", role: .destructive) { save(nil) }
                }
                Spacer()
                Button("Cancel") { editing = false }
                Button("Save") { save(Self.dayString(draft)) }
                    .buttonStyle(.borderedProminent)
            }
        }
        .padding(WTSpacing.lg)
        .frame(minWidth: 320)
        .presentationCompactAdaptation(.popover)
    }

    private func save(_ date: String?) {
        editing = false
        guard date != show.nextEpisodeAirDate else { return }
        Task { await store.setReturnDate(date, for: show) }
    }

    private static func dayString(_ date: Date) -> String {
        let c = utc.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 1, c.day ?? 1)
    }

    /// Today's local calendar day as a UTC midnight, so the picker opens on the day the user sees.
    private static func utcMidnight(of date: Date) -> Date {
        let local = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return utc.date(from: local) ?? date
    }
}
