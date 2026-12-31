import CoreGraphics
import SwiftUI

/// Corner radii. Always used with `.continuous`; inside glass/sheet containers prefer `ConcentricRectangle`.
public enum WTRadius {
    public static var card: CGFloat {
        #if os(tvOS)
        16
        #else
        12
        #endif
    }
    public static let thumb: CGFloat = 6
    public static let bubble: CGFloat = 18
    public static let input: CGFloat = 22
    public static let button: CGFloat = 12
    public static var hero: CGFloat {
        #if os(tvOS)
        20
        #else
        16
        #endif
    }
    public static let row: CGFloat = 14

    /// Convenience: continuous rounded rectangle for a token.
    public static func shape(_ radius: CGFloat) -> RoundedRectangle {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
    }
}
