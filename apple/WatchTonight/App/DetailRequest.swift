import WatchTonightKit

/// A request to present show detail over an ordered list (UI-SPEC §2: `lists.detailSequence(for:)` or result order).
nonisolated struct DetailRequest: Hashable, Sendable, Identifiable {
    var list: [Show.ID]
    var current: Show.ID

    var id: Show.ID { current }

    init(list: [Show.ID], current: Show.ID) {
        self.list = list
        self.current = current
    }

    init(shows: [Show], current: Show) {
        self.init(list: shows.map(\.id), current: current.id)
    }
}
