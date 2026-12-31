import Foundation
import Testing
@testable import WatchTonightKit

@Suite("SnapshotCache")
struct SnapshotCacheTests {
    @Test func saveLoadClearRoundTrip() async throws {
        let dir = TestEnv.tempDirectory().appending(path: "nested", directoryHint: .isDirectory)   // created lazily
        let cache = SnapshotCache(directory: dir)
        let shows = try Fixtures.liveShows()
        let meta = try Fixtures.liveMeta()
        let snapshot = SnapshotCache.Snapshot(shows: shows, serviceMeta: meta, savedAt: Date(timeIntervalSince1970: 1_800_000_000), baseURL: "https://a")
        await cache.save(snapshot)
        let loaded = await cache.load(baseURL: "https://a")
        #expect(loaded == snapshot)
        #expect(await cache.load(baseURL: "https://other") == nil)      // keyed by base URL
        await cache.clear()
        #expect(await cache.load(baseURL: "https://a") == nil)
    }

    @Test func corruptFileIsIgnored() async throws {
        let dir = TestEnv.tempDirectory()
        let cache = SnapshotCache(directory: dir)
        try Data("{not json".utf8).write(to: cache.fileURL)
        #expect(await cache.load(baseURL: "x") == nil)
        let wrongVersion = SnapshotCache.Snapshot(shows: [], serviceMeta: [], savedAt: .now, baseURL: "x", version: 99)
        await cache.save(wrongVersion)
        #expect(await cache.load(baseURL: "x") == nil)
    }
}
