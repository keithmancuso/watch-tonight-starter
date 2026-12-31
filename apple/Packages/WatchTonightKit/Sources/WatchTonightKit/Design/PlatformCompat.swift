import SwiftUI

/// Glass variants. SPEC-DEVIATION: the spec names `GlassStyle`, which does not exist; SwiftUI's `Glass`
/// type is unavailable on visionOS, so shared code uses this enum and the wrapper maps it per platform.
public enum WTGlassStyle: Sendable, Hashable {
    case regular, clear, identity
    case regularTinted(Color)

    #if !os(visionOS)
    var glass: Glass {
        switch self {
        case .regular: .regular
        case .clear: .clear
        case .identity: .identity
        case .regularTinted(let color): .regular.tint(color)
        }
    }
    #endif
}

/// Availability-verified wrappers (SwiftUI swiftinterfaces for iOS/macOS/tvOS/visionOS 26.4). Shared
/// feature code calls these and never touches the underlying APIs directly.
public extension View {
    /// visionOS: `glassBackgroundEffect(in:)`; others: `glassEffect(_:in:)`.
    @ViewBuilder
    func wtGlass(_ style: WTGlassStyle = .regular, in shape: some InsettableShape = Capsule()) -> some View {
        #if os(visionOS)
        glassBackgroundEffect(in: shape)
        #else
        glassEffect(style.glass, in: shape)
        #endif
    }

    /// visionOS: `.bordered`/`.borderedProminent`; others: `.glass`/`.glassProminent`.
    @ViewBuilder
    func wtGlassButtonStyle(prominent: Bool = false) -> some View {
        #if os(visionOS)
        if prominent { buttonStyle(.borderedProminent) } else { buttonStyle(.bordered) }
        #else
        if prominent { buttonStyle(.glassProminent) } else { buttonStyle(.glass) }
        #endif
    }

    /// `matchedTransitionSource`; identity on macOS (zoom transitions are unavailable there, D9).
    @ViewBuilder
    func wtZoomSource(id: some Hashable, in namespace: Namespace.ID) -> some View {
        #if os(macOS)
        self
        #else
        matchedTransitionSource(id: id, in: namespace)
        #endif
    }

    /// `navigationTransition(.zoom(sourceID:in:))`; identity on macOS (system push).
    @ViewBuilder
    func wtZoomTransition(sourceID: some Hashable, in namespace: Namespace.ID) -> some View {
        #if os(macOS)
        self
        #else
        navigationTransition(.zoom(sourceID: sourceID, in: namespace))
        #endif
    }

    /// `scrollEdgeEffectStyle(.soft, for:)` except visionOS.
    @ViewBuilder
    func wtSoftEdge(_ edge: VerticalEdge) -> some View {
        #if os(visionOS)
        self
        #else
        scrollEdgeEffectStyle(.soft, for: edge == .top ? .top : .bottom)
        #endif
    }

    /// `navigationSubtitle` except visionOS/tvOS (identity).
    @ViewBuilder
    func wtSubtitle(_ text: Text) -> some View {
        #if os(visionOS) || os(tvOS)
        self
        #else
        navigationSubtitle(text)
        #endif
    }

    /// macOS: window container background; iOS/tvOS: plain background; visionOS: identity (system glass window).
    @ViewBuilder
    func wtWindowCanvas() -> some View {
        #if os(macOS)
        containerBackground(WTColor.background, for: .window)
        #elseif os(visionOS)
        self
        #else
        background(WTColor.background.ignoresSafeArea())
        #endif
    }

    /// macOS: `pointerStyle(.link)`; others identity.
    @ViewBuilder
    func wtLinkPointer() -> some View {
        #if os(macOS)
        pointerStyle(.link)
        #else
        self
        #endif
    }

    /// iOS only: `scrollDismissesKeyboard(.interactively)`.
    @ViewBuilder
    func wtDismissesKeyboardInteractively() -> some View {
        #if os(iOS)
        scrollDismissesKeyboard(.interactively)
        #else
        self
        #endif
    }

    /// `textSelection(.enabled)` except tvOS.
    @ViewBuilder
    func wtTextSelectable() -> some View {
        #if os(tvOS)
        self
        #else
        textSelection(.enabled)
        #endif
    }
}
