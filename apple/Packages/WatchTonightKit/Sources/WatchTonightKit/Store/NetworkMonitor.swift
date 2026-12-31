import Foundation
import Network
import Observation

/// `NWPathMonitor` wrapper. `init(simulatedOnline:)` gives tests a switch instead of a real monitor.
@MainActor @Observable
public final class NetworkMonitor {
    public private(set) var isOnline: Bool

    @ObservationIgnored private var monitor: NWPathMonitor?
    @ObservationIgnored private let simulated: Bool

    public init() {
        isOnline = true
        simulated = false
    }

    public init(simulatedOnline: Bool) {
        isOnline = simulatedOnline
        simulated = true
    }

    public func start() {
        guard !simulated, monitor == nil else { return }
        let monitor = NWPathMonitor()
        monitor.pathUpdateHandler = { [weak self] path in
            let online = path.status == .satisfied
            Task { @MainActor [weak self] in self?.isOnline = online }
        }
        monitor.start(queue: DispatchQueue(label: "com.example.WatchTonight.network"))
        self.monitor = monitor
    }

    public func stop() {
        monitor?.cancel()
        monitor = nil
    }

    /// Test hook (no-op for real monitors).
    public func setSimulatedOnline(_ online: Bool) {
        guard simulated else { return }
        isOnline = online
    }
}
