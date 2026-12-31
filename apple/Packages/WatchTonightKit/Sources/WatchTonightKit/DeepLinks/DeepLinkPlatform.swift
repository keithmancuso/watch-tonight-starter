import Foundation

/// Which platform's deep-link table applies (§3.9). `current` is a computed getter (§4 rule 5).
public enum DeepLinkPlatform: Sendable, Hashable, CaseIterable {
    case iOS, macOS, tvOS, visionOS

    public static var current: DeepLinkPlatform {
        #if os(iOS)
        .iOS
        #elseif os(macOS)
        .macOS
        #elseif os(tvOS)
        .tvOS
        #else
        .visionOS
        #endif
    }

    /// iOS and visionOS share one column of the resolution table.
    var usesIOSTable: Bool { self == .iOS || self == .visionOS }

    /// tvOS has no browser, so `.web` fallbacks are never produced (D31).
    var hasBrowser: Bool { self != .tvOS }
}
