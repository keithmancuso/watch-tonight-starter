import Foundation
import Synchronization

/// Injectable time source so the store's "15 s since last refresh" / polling rules are testable.
///
/// Note: this shadows `Swift.Clock` inside the Kit; app code that needs the standard-library protocol
/// can spell it `_Concurrency.Clock`.
public protocol Clock: Sendable {
    var now: Date { get }
    func sleep(for duration: Duration) async throws
}

public struct SystemClock: Clock {
    public init() {}
    public var now: Date { Date() }
    public func sleep(for duration: Duration) async throws {
        try await Task.sleep(for: duration)
    }
}

/// Deterministic clock for tests: time only moves when `advance(by:)` / `set(_:)` is called, and
/// sleepers wake when their deadline is reached.
public final class ManualClock: Clock, Sendable {
    private struct Sleeper {
        let id: Int
        let deadline: Date
        let continuation: CheckedContinuation<Void, any Error>
    }
    private struct State {
        var now: Date
        var sleepers: [Sleeper] = []
        var nextID = 0
    }

    private let state: Mutex<State>

    public init(now: Date = Date(timeIntervalSince1970: 1_790_000_000)) {
        state = Mutex(State(now: now))
    }

    public var now: Date { state.withLock { $0.now } }

    /// Number of tasks currently suspended in `sleep(for:)`.
    public var sleeperCount: Int { state.withLock { $0.sleepers.count } }

    public func sleep(for duration: Duration) async throws {
        let seconds = Double(duration.components.seconds) + Double(duration.components.attoseconds) / 1e18
        let id = state.withLock { s in
            s.nextID += 1
            return s.nextID
        }
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
                let deadline = now.addingTimeInterval(seconds)
                let fireNow = state.withLock { s -> Bool in
                    if deadline <= s.now { return true }
                    s.sleepers.append(Sleeper(id: id, deadline: deadline, continuation: continuation))
                    return false
                }
                if fireNow { continuation.resume(); return }
                // Already cancelled on entry: the handler below ran before we registered, so resume here.
                // `remove(id)` is atomic, so exactly one side resumes when cancellation races registration.
                if Task.isCancelled, let sleeper = removeSleeper(id) {
                    sleeper.continuation.resume(throwing: CancellationError())
                }
            }
        } onCancel: {
            removeSleeper(id)?.continuation.resume(throwing: CancellationError())
        }
    }

    private func removeSleeper(_ id: Int) -> Sleeper? {
        state.withLock { s -> Sleeper? in
            guard let index = s.sleepers.firstIndex(where: { $0.id == id }) else { return nil }
            return s.sleepers.remove(at: index)
        }
    }

    public func advance(by interval: TimeInterval) {
        set(now.addingTimeInterval(interval))
    }

    public func set(_ date: Date) {
        let due = state.withLock { s -> [Sleeper] in
            s.now = date
            let (ready, waiting) = s.sleepers.reduce(into: ([Sleeper](), [Sleeper]())) { acc, sleeper in
                if sleeper.deadline <= date { acc.0.append(sleeper) } else { acc.1.append(sleeper) }
            }
            s.sleepers = waiting
            return ready
        }
        for sleeper in due.sorted(by: { $0.deadline < $1.deadline }) {
            sleeper.continuation.resume()
        }
    }
}
