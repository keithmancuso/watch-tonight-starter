import Foundation

/// DEBUG-only launch arguments used by the screenshot workflow (UI-SPEC §15):
/// `-WTScreenshotTab <watching|sports|movies|news|next|profile>` preselects a tab,
/// `-WTScreenshotDetail <showID>` opens that show's detail once the store has loaded.
enum TVLaunchArguments {
    static var screenshotTab: TVTab? {
        #if DEBUG
        value(after: "-WTScreenshotTab").flatMap { raw in TVTab.allCases.first { $0.rawValue.lowercased() == raw.lowercased() } }
        #else
        nil
        #endif
    }

    /// `settings` is not a tab: it opens the Settings screen from Profile.
    static var wantsSettings: Bool {
        #if DEBUG
        value(after: "-WTScreenshotTab")?.lowercased() == "settings"
        #else
        false
        #endif
    }

    static var screenshotDetailID: String? {
        #if DEBUG
        value(after: "-WTScreenshotDetail")
        #else
        nil
        #endif
    }

    /// `-WTScreenshotClaude` opens the Ask Claude bar once the store has loaded; `-WTScreenshotClaude "<text>"` also
    /// sends that text (costs one /api/agent call).
    static var opensClaude: Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("-WTScreenshotClaude")
        #else
        false
        #endif
    }

    static var claudeScreenshotText: String? {
        #if DEBUG
        value(after: "-WTScreenshotClaude").flatMap { $0.hasPrefix("-") ? nil : $0 }
        #else
        nil
        #endif
    }

    /// `-WTScreenshotFocus first` moves focus onto the first poster once a grid appears.
    static var focusesFirstCard: Bool {
        #if DEBUG
        value(after: "-WTScreenshotFocus") == "first"
        #else
        false
        #endif
    }

    private static func value(after flag: String) -> String? {
        let arguments = CommandLine.arguments
        guard let index = arguments.firstIndex(of: flag), index + 1 < arguments.count else { return nil }
        let value = arguments[index + 1]
        return value.hasPrefix("-") ? nil : value
    }
}
