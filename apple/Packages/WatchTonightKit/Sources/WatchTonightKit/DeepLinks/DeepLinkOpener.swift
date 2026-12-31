import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// Walks a `DeepLinkPlan`'s candidates with the SwiftUI `openURL` action (§3.9).
///
/// iOS/visionOS: custom schemes are attempted only when `UIApplication.canOpenURL` says the app is
/// installed (the app's Info.plist must list them under `LSApplicationQueriesSchemes`); tvOS: plain
/// `openURL` chain; macOS: only the first https candidate (custom schemes are never attempted).
@MainActor
public struct DeepLinkOpener {
    private let openURL: OpenURLAction
    private let platform: DeepLinkPlatform

    public init(openURL: OpenURLAction) {
        self.init(openURL: openURL, platform: .current)
    }

    init(openURL: OpenURLAction, platform: DeepLinkPlatform) {
        self.openURL = openURL
        self.platform = platform
    }

    /// `true` when a candidate was accepted. Callers show the fallback `confirmationDialog` on `false`.
    public func open(_ plan: DeepLinkPlan) async -> Bool {
        for url in attemptOrder(plan) {
            if await attempt(url) { return true }
        }
        return false
    }

    /// Opens a fallback URL (web / search-in-app / App Store). `false` for `.none`.
    public func openFallback(_ plan: DeepLinkPlan) async -> Bool {
        guard let url = plan.fallback.url else { return false }
        return await attempt(url)
    }

    func attemptOrder(_ plan: DeepLinkPlan) -> [URL] {
        switch platform {
        case .macOS:
            return plan.firstWebCandidate.map { [$0] } ?? []
        case .iOS, .visionOS, .tvOS:
            return plan.candidates
        }
    }

    private func attempt(_ url: URL) async -> Bool {
        if platform.usesIOSTable, !DeepLinkResolver.Input.isWeb(url), !Self.canOpenCustomScheme(url) {
            return false
        }
        return await withCheckedContinuation { continuation in
            openURL(url) { accepted in continuation.resume(returning: accepted) }
        }
    }

    /// UIKit installed-app probe (iOS/visionOS). Always true elsewhere so the chain proceeds.
    static func canOpenCustomScheme(_ url: URL) -> Bool {
        #if os(iOS) || os(visionOS)
        UIApplication.shared.canOpenURL(url)
        #else
        true
        #endif
    }
}
