import Dispatch
import Foundation
import Synchronization

/// Synchronous in-memory artwork cache so cache hits render on the first frame without a fade.
///
/// A small least-recently-used cache bounded by decoded byte cost. It replaced `NSCache` on 2026-11-15:
/// `NSCache` may drop entries whenever it likes (it did, right after `store`, on the Mac Mini), which made
/// cache hits unpredictable and the Kit tests fail. Memory pressure is still honoured: a warning or critical
/// event from the system empties the cache.
public final class ImageMemoryCache: @unchecked Sendable {
    private struct Entry {
        let image: LoadedImage
        let cost: Int
        var lastUse: UInt64
    }

    private struct State {
        var entries: [String: Entry] = [:]
        var totalCost = 0
        var clock: UInt64 = 0
        var hits = 0
        var misses = 0
    }

    private let limitBytes: Int
    private let state = Mutex(State())
    private let pressureSource: any DispatchSourceMemoryPressure

    public init(limitBytes: Int = 96 << 20) {
        self.limitBytes = limitBytes
        pressureSource = DispatchSource.makeMemoryPressureSource(eventMask: [.warning, .critical], queue: .global(qos: .utility))
        pressureSource.setEventHandler { [weak self] in self?.removeAll() }
        pressureSource.activate()
    }

    deinit {
        pressureSource.cancel()
    }

    public func cached(for key: String) -> LoadedImage? {
        state.withLock { s in
            guard var entry = s.entries[key] else {
                s.misses += 1
                return nil
            }
            s.hits += 1
            s.clock += 1
            entry.lastUse = s.clock
            s.entries[key] = entry
            return entry.image
        }
    }

    public func store(_ image: LoadedImage, for key: String) {
        let cost = max(image.byteCost, 1)
        guard cost <= limitBytes else { return }               // would evict everything else and still not fit
        state.withLock { s in
            if let old = s.entries.removeValue(forKey: key) { s.totalCost -= old.cost }
            s.clock += 1
            s.entries[key] = Entry(image: image, cost: cost, lastUse: s.clock)
            s.totalCost += cost
            while s.totalCost > limitBytes,
                  let oldest = s.entries.min(by: { $0.value.lastUse < $1.value.lastUse }) {
                s.entries.removeValue(forKey: oldest.key)
                s.totalCost -= oldest.value.cost
            }
        }
    }

    public func remove(for key: String) {
        state.withLock { s in
            if let old = s.entries.removeValue(forKey: key) { s.totalCost -= old.cost }
        }
    }

    public func removeAll() {
        state.withLock { s in
            s.entries.removeAll(keepingCapacity: false)
            s.totalCost = 0
        }
    }

    /// (hits, misses) since creation — diagnostics and tests only.
    public var statistics: (hits: Int, misses: Int) {
        state.withLock { ($0.hits, $0.misses) }
    }
}
