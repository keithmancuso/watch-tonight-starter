import SwiftUI

/// Every `withAnimation` in the apps goes through `resolved(_:reduceMotion:)`.
public enum WTMotion {
    public static let press = Animation.snappy(duration: 0.2)
    public static let layout = Animation.spring(duration: 0.45, bounce: 0.2)
    public static let settle = Animation.spring(duration: 0.45, bounce: 0.35)
    public static let swipeCommit = Animation.spring(duration: 0.35, bounce: 0.2)
    public static let swipeCancel = Animation.interactiveSpring(response: 0.3, dampingFraction: 0.75)
    public static let fade = Animation.easeOut(duration: 0.2)
    public static let hover = Animation.snappy(duration: 0.18)
    public static let reflow = Animation.smooth(duration: 0.25)

    /// Reduce Motion → a short cross-fade (`isTranslation` → nil, i.e. no animation at all).
    public static func resolved(_ animation: Animation, reduceMotion: Bool, isTranslation: Bool = false) -> Animation? {
        guard reduceMotion else { return animation }
        return isTranslation ? nil : .easeInOut(duration: 0.18)
    }

    public static let reducedFade = Animation.easeInOut(duration: 0.18)
}
