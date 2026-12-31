import SwiftUI
import WatchTonightKit

#if os(macOS)
import AppKit

/// The running app's icon (128 pt on Mac, UI-SPEC §10).
struct AppIconImage: View {
    static let aboutSize: CGFloat = 128
    let size: CGFloat

    var body: some View {
        Image(nsImage: NSApp.applicationIconImage)
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

#else
import UIKit

/// The app icon from the bundle's primary icon files (96 pt, UI-SPEC §10); a brand tile when unavailable (visionOS stack).
struct AppIconImage: View {
    static let aboutSize: CGFloat = 96
    let size: CGFloat

    var body: some View {
        Group {
            if let icon = Self.primaryIcon() {
                Image(uiImage: icon)
                    .resizable()
                    .scaledToFit()
            } else {
                WTColor.brand
                    .overlay {
                        Image(systemName: "tv")
                            .font(.system(size: size * 0.45, weight: .semibold))
                            .foregroundStyle(.white)
                    }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.22, style: .continuous))
        .accessibilityHidden(true)
    }

    private static func primaryIcon() -> UIImage? {
        let icons = Bundle.main.infoDictionary?["CFBundleIcons"] as? [String: Any]
        let primary = icons?["CFBundlePrimaryIcon"] as? [String: Any]
        let files = primary?["CFBundleIconFiles"] as? [String]
        if let name = files?.last, let image = UIImage(named: name) { return image }
        return UIImage(named: "AppIcon")
    }
}

#endif
