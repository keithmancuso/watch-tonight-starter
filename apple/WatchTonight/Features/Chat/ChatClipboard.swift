#if os(macOS)
import AppKit

/// Copies transcript text to the pasteboard (AppKit).
enum ChatClipboard {
    static func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}
#else
import UIKit

/// Copies transcript text to the pasteboard (UIKit: iOS, iPadOS, visionOS).
enum ChatClipboard {
    static func copy(_ text: String) {
        UIPasteboard.general.string = text
    }
}
#endif
