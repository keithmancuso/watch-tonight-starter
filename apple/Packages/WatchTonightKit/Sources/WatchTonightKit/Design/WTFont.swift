import SwiftUI

public enum WTFont {
    public static var cardTitle: Font {
        #if os(tvOS)
        .callout.weight(.semibold)
        #else
        .subheadline.weight(.semibold)
        #endif
    }
    public static let meta: Font = .caption
    public static let sectionHeader: Font = .headline
    /// Pair with `.textCase(.uppercase)` and `.tracking(WTFont.eyebrowTracking)`.
    public static let eyebrow: Font = .caption.weight(.semibold)
    public static let eyebrowTracking: CGFloat = 0.5
    /// Counts: monospaced digits, rounded design.
    public static let counts: Font = .system(.body, design: .rounded).monospacedDigit()
    public static let countsCaption: Font = .system(.caption, design: .rounded).monospacedDigit()
}
