import SwiftUI
import WatchTonightKit

/// tvOS animation table (UI-SPEC §9 Motion). Always resolved through `WTMotion.resolved`.
enum TVMotion {
    static let focusIn = Animation.spring(duration: 0.30, bounce: 0.15)
    static let focusOut = Animation.smooth(duration: 0.22)
    static let listDiff = Animation.smooth(duration: 0.3)
    static let notice = Animation.spring(duration: 0.35, bounce: 0.2)


    static func resolved(_ animation: Animation, reduceMotion: Bool, isTranslation: Bool = false) -> Animation? {
        WTMotion.resolved(animation, reduceMotion: reduceMotion, isTranslation: isTranslation)
    }
}
