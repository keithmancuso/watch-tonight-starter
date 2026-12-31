import SwiftUI

#if os(iOS) || os(visionOS)

extension View {
    /// URL keyboard, no autocapitalization/autocorrection (iOS-only modifiers live here, UI-SPEC §10).
    func urlFieldTraits() -> some View {
        keyboardType(.URL)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .textContentType(.URL)
    }
}

#else

extension View {
    /// macOS: autocorrection off is the only relevant trait.
    func urlFieldTraits() -> some View {
        autocorrectionDisabled()
    }
}

#endif
