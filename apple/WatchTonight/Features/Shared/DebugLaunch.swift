import Foundation

/// DEBUG launch-argument facts shared by feature code. The platform hooks (`PlatformLifecycle`, `DebugScreenshot`)
/// parse the `--wt-*` arguments; features only need to know whether this is a scripted screenshot run.
enum DebugLaunch {
    /// True when any `--wt-*` launch argument is present (screenshot/automation launches). Composers skip
    /// auto-focus so the software keyboard does not cover iPad/visionOS captures. Always false in Release.
    static let isScripted: Bool = {
        #if DEBUG
        CommandLine.arguments.contains { $0.hasPrefix("--wt-") }
        #else
        false
        #endif
    }()
}
