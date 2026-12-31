import Foundation

/// A persistent, user-facing store error. No auto-dismiss timers live here (D10).
public struct StoreError: Identifiable, Sendable, Equatable {
    public let id: UUID
    public let message: String
    public let kind: Kind
    public let retry: Retry?

    public enum Kind: Sendable { case refresh, mutation, offline }

    public enum Retry: Sendable, Equatable {
        case refresh
        case patch(ShowPatch, showID: Show.ID)
    }

    public init(id: UUID = UUID(), message: String, kind: Kind, retry: Retry? = nil) {
        self.id = id
        self.message = message
        self.kind = kind
        self.retry = retry
    }
}
