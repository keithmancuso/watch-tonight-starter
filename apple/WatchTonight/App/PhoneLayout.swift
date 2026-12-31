import SwiftUI
#if os(iOS)
import UIKit
#endif

/// The iPhone layout (Frame-style tabs, Watching trays, chat pill) applies on every iPhone, including the iPhone Duo
/// unfolded, where the inner screen reports a regular width class. iPad, Mac and visionOS keep the width-class rule.
enum PhoneLayout {
    @MainActor static var isPhone: Bool {
        #if os(iOS)
        UIDevice.current.userInterfaceIdiom == .phone
        #else
        false
        #endif
    }

    @MainActor static func isCompact(_ sizeClass: UserInterfaceSizeClass?) -> Bool {
        isPhone || sizeClass == .compact
    }
}
