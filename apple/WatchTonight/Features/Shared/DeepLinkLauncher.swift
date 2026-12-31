import SwiftUI
import WatchTonightKit

/// Opens a `DeepLinkPlan` through the Kit opener and, when every candidate is refused, keeps the plan so the
/// owning view can show the fallback `confirmationDialog` (UI-SPEC §11 — never a toast).
@MainActor @Observable
final class DeepLinkLauncher {
    var failedPlan: DeepLinkPlan?

    func open(_ plan: DeepLinkPlan, openURL: OpenURLAction) async {
        let opener = DeepLinkOpener(openURL: openURL)
        if await opener.open(plan) { return }
        failedPlan = plan
    }
}

/// `confirmationDialog("Couldn't open {App}")` with the plan's fallback action (Open website / Search in app / Get the app).
struct DeepLinkFailureDialog: ViewModifier {
    @Bindable var launcher: DeepLinkLauncher
    @Environment(\.openURL) private var openURL

    func body(content: Content) -> some View {
        content.confirmationDialog(
            Text("Couldn't open \(launcher.failedPlan?.service.appName ?? "the app")"),
            isPresented: Binding(
                get: { launcher.failedPlan != nil },
                set: { if !$0 { launcher.failedPlan = nil } }
            ),
            titleVisibility: .visible,
            presenting: launcher.failedPlan
        ) { plan in
            if let title = plan.fallback.actionTitle {
                Button(title) {
                    Task { _ = await DeepLinkOpener(openURL: openURL).openFallback(plan) }
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: { plan in
            Text(plan.opensShowDirectly
                 ? "The \(plan.service.appName) app didn't accept the link."
                 : "\(plan.service.appName) isn't available here.")
        }
    }
}

extension View {
    func deepLinkFailureDialog(_ launcher: DeepLinkLauncher) -> some View {
        modifier(DeepLinkFailureDialog(launcher: launcher))
    }
}
