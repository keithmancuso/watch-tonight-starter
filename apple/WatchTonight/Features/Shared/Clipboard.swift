#if os(macOS)
import AppKit

/// Copy helpers for context menus ("Copy Title", "Copy Link"). Whole-file platform alternative (ARCHITECTURE §11).
enum Clipboard {
    static func copy(_ string: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(string, forType: .string)
    }

    static func copy(_ url: URL) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(url.absoluteString, forType: .string)
    }
}
#else
import UIKit

/// Copy helpers for context menus ("Copy Title", "Copy Link"). Whole-file platform alternative (ARCHITECTURE §11).
enum Clipboard {
    static func copy(_ string: String) {
        UIPasteboard.general.string = string
    }

    static func copy(_ url: URL) {
        UIPasteboard.general.url = url
    }
}
#endif
