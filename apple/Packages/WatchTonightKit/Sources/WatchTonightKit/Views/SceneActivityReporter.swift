import SwiftUI

/// Wires one window's `scenePhase` to the store's reference-counted activity (D13).
/// Attach to every window root; each instance reports under its own id.
public struct SceneActivityReporter: ViewModifier {
    private let store: ShowStore
    @Environment(\.scenePhase) private var scenePhase
    @State private var sceneID = UUID().uuidString
    @State private var isReportedActive = false

    public init(store: ShowStore) { self.store = store }

    public func body(content: Content) -> some View {
        content
            .onChange(of: scenePhase, initial: true) { _, phase in
                report(active: phase == .active)
            }
            .onDisappear { report(active: false) }
    }

    private func report(active: Bool) {
        guard active != isReportedActive else { return }
        isReportedActive = active
        if active { store.sceneDidBecomeActive(id: sceneID) } else { store.sceneDidResignActive(id: sceneID) }
    }
}

public extension View {
    func sceneActivityReporter(store: ShowStore) -> some View {
        modifier(SceneActivityReporter(store: store))
    }
}
