import Foundation

/// Network boundary of the Kit. `ShowStore` only talks to this protocol (tests inject a `MockAPI`).
public protocol WatchTonightAPIClient: Sendable {
    func fetchShows() async throws(APIError) -> [Show]
    func fetchServiceMeta() async throws(APIError) -> [ServiceMetaRecord]
    func patchShows(_ patches: [ShowPatch]) async throws(APIError)
    /// `POST /delete-show` — removes the row matching the show's title + service.
    func deleteShow(_ show: Show) async throws(APIError)
}
