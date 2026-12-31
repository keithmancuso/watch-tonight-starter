import Foundation

/// One-shot notifications consumed by each app's UI-state object via `onChange(of: store.lastEvent)` (D11).
public struct StoreEvent: Identifiable, Sendable, Equatable {
    public let id: UUID
    public let kind: Kind
    public let date: Date

    public enum Kind: Sendable, Equatable {
        case mutationApplied(showID: Show.ID, summary: String)
        /// The row is gone from `shows`; detail screens showing it should dismiss.
        case showDeleted(showID: Show.ID, title: String)
        case mutationFailed(StoreError)
        case refreshFailed(StoreError)
        case wentOffline
        case cameOnline
        case refreshed
    }

    public init(id: UUID = UUID(), kind: Kind, date: Date) {
        self.id = id
        self.kind = kind
        self.date = date
    }
}
