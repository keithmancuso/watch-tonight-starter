import Observation
import SwiftUI
import WatchTonightKit

/// tvOS deep-link driver over the Kit resolver/opener (UI-SPEC §9, D31). Holds the failed plan so the
/// screen can present the fallback `confirmationDialog` (`.searchInApp` / `.appStore`; never `.web`).
@Observable
final class TVDeepLinkOpener {
    struct Failure: Identifiable, Equatable {
        let id: UUID
        var plan: DeepLinkPlan
    }

    enum PlayPauseAction: Equatable {
        case open(DeepLinkPlan)
        case trailer(DeepLinkPlan)

        var plan: DeepLinkPlan {
            switch self {
            case .open(let plan), .trailer(let plan): plan
            }
        }

        /// Focus-overlay hint next to `playpause.fill`.
        var hint: LocalizedStringKey {
            switch self {
            case .open: "Open"
            case .trailer: "Trailer"
            }
        }
    }

    var failure: Failure?

    /// Play/Pause: open in the service; Up Next / New shows prefer the trailer when one exists (UI-SPEC §12).
    static func playPauseAction(for show: Show) -> PlayPauseAction? {
        let trailer = DeepLinkResolver.trailerPlan(for: show)
        let open = DeepLinkResolver.plan(for: show)
        switch show.effectiveStatus {
        case .upNext, .recommended:
            if let trailer { return .trailer(trailer) }
            return open.map { .open($0) }
        default:
            if let open { return .open(open) }
            return trailer.map { .trailer($0) }
        }
    }

    func open(_ plan: DeepLinkPlan, openURL: OpenURLAction) {
        Task {
            let accepted = await DeepLinkOpener(openURL: openURL).open(plan)
            if !accepted { failure = Failure(id: UUID(), plan: plan) }
        }
    }

    func openShow(_ show: Show, openURL: OpenURLAction) {
        guard let plan = DeepLinkResolver.plan(for: show) else { return }
        open(plan, openURL: openURL)
    }

    func openTrailer(_ show: Show, openURL: OpenURLAction) {
        guard let plan = DeepLinkResolver.trailerPlan(for: show) else { return }
        open(plan, openURL: openURL)
    }

    func playPause(_ show: Show, openURL: OpenURLAction) {
        guard let action = Self.playPauseAction(for: show) else { return }
        open(action.plan, openURL: openURL)
    }

    func openFallback(openURL: OpenURLAction) {
        guard let plan = failure?.plan else { return }
        failure = nil
        Task { _ = await DeepLinkOpener(openURL: openURL).openFallback(plan) }
    }
}

/// "Couldn't open {App}" dialog with the plan's fallback action (UI-SPEC §11).
struct TVDeepLinkFailureDialog: ViewModifier {
    @Bindable var opener: TVDeepLinkOpener
    @Environment(\.openURL) private var openURL

    func body(content: Content) -> some View {
        content.confirmationDialog(
            Text("Couldn't open \(opener.failure?.plan.service.appName ?? "the app")"),
            isPresented: Binding(get: { opener.failure != nil }, set: { if !$0 { opener.failure = nil } }),
            titleVisibility: .visible
        ) {
            if let title = opener.failure?.plan.fallback.actionTitle {
                Button(title) { opener.openFallback(openURL: openURL) }
            }
            Button("Cancel", role: .cancel) { opener.failure = nil }
        } message: {
            Text("The app may not be installed on this Apple TV.")
        }
    }
}

extension View {
    func tvDeepLinkFailureDialog(_ opener: TVDeepLinkOpener) -> some View {
        modifier(TVDeepLinkFailureDialog(opener: opener))
    }
}
