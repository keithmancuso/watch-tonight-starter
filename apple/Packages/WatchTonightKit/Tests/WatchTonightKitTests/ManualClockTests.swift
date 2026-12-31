import Foundation
import Testing
@testable import WatchTonightKit

@Suite("ManualClock")
struct ManualClockTests {
    @Test func sleepersWakeWhenAdvanced() async {
        let clock = ManualClock(now: Date(timeIntervalSince1970: 0))
        let task = Task { try await clock.sleep(for: .seconds(60)) }
        while clock.sleeperCount == 0 { await Task.yield() }
        clock.advance(by: 30)
        #expect(clock.sleeperCount == 1)
        clock.advance(by: 30)
        let result = await task.result
        #expect((try? result.get()) != nil)
        #expect(clock.now == Date(timeIntervalSince1970: 60))
    }

    /// F15: a task that is already cancelled when it calls `sleep` must not hang.
    @Test func sleepFromAlreadyCancelledTaskThrowsImmediately() async {
        let clock = ManualClock()
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            try await clock.sleep(for: .seconds(10))
        }
        let result = await task.result
        #expect((try? result.get()) == nil)
        #expect(clock.sleeperCount == 0)
    }

    @Test func cancellationThrows() async {
        let clock = ManualClock()
        let task = Task { try await clock.sleep(for: .seconds(10)) }
        while clock.sleeperCount == 0 { await Task.yield() }
        task.cancel()
        let result = await task.result
        #expect((try? result.get()) == nil)
        #expect(clock.sleeperCount == 0)
    }
}
