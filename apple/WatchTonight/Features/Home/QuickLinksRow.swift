import SwiftUI
import WatchTonightKit

/// The app row under the Watching hero (2026-12-29, after the Frame TV app): one brand-colored button per streaming
/// app, in a fixed order, that opens the app's home screen. No Hulu (Alex watches it inside Disney+); Starz only
/// while a show on the lists is on it.
struct QuickLinksRow: View {
    @Environment(ShowStore.self) private var store
    @Environment(\.openURL) private var openURL
    @State private var launcher = DeepLinkLauncher()

    private var apps: [DeepLinkResolver.QuickApp] {
        DeepLinkResolver.QuickApp.allCases.filter { app in
            app != .starz || store.shows.contains { $0.streamingService == .starz }
        }
    }

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: WTSpacing.sm) {
                ForEach(apps) { app in
                    Button {
                        Task { await launcher.open(DeepLinkResolver.homePlan(for: app), openURL: openURL) }
                    } label: {
                        QuickAppTile(app: app)
                    }
                    .buttonStyle(CardButtonStyle())
                    .accessibilityLabel(Text("Open \(app.appName)"))
                }
            }
            .padding(.horizontal, WTSpacing.lg)
        }
        .scrollIndicators(.hidden)
        .deepLinkFailureDialog(launcher)
    }
}

private struct QuickAppTile: View {
    let app: DeepLinkResolver.QuickApp

    static let size = CGSize(width: 96, height: 54)

    var body: some View {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(background)
            .overlay {
                if outlined {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(.white.opacity(0.18), lineWidth: 1)
                }
            }
            .overlay { logo }
            .frame(width: Self.size.width, height: Self.size.height)
    }

    @ViewBuilder
    private var logo: some View {
        if app == .peacock {
            HStack(alignment: .top, spacing: 2) {
                Text(verbatim: "peacock").font(.system(size: 19, weight: .black)).kerning(-0.8)
                Circle().fill(.yellow).frame(width: 5, height: 5).padding(.top, 3)
            }
            .foregroundStyle(.white)
        } else {
            Image("Logos/\(app.rawValue)")
                .resizable()
                .renderingMode(.template)
                .scaledToFit()
                .foregroundStyle(app == .spotify ? Color.black : Color.white)
                .frame(maxWidth: 70, maxHeight: logoHeight)
        }
    }

    /// Logo heights per app (the TV's tuned sizes, scaled to a 54 pt tile).
    private var logoHeight: CGFloat {
        switch app {
        case .netflix, .disney, .paramount: 30
        case .appletv, .youtube: 24
        case .spotify: 28
        case .prime, .max: 18
        case .starz: 15
        case .peacock: 24
        }
    }

    private var outlined: Bool { [.peacock, .appletv, .starz].contains(app) }

    private var background: AnyShapeStyle {
        switch app {
        case .netflix: AnyShapeStyle(Color(hex: 0xE50914))
        case .prime: AnyShapeStyle(Color(hex: 0x00A8E1))
        case .disney: AnyShapeStyle(LinearGradient(colors: [Color(hex: 0x0B1F5C), Color(hex: 0x1B5FCB)], startPoint: .topLeading, endPoint: .bottomTrailing))
        case .max: AnyShapeStyle(LinearGradient(colors: [Color(hex: 0x002BE7), Color(hex: 0x6E2CF2)], startPoint: .topLeading, endPoint: .bottomTrailing))
        case .peacock: AnyShapeStyle(Color.black)
        case .paramount: AnyShapeStyle(Color(hex: 0x0064FF))
        case .appletv: AnyShapeStyle(Color(hex: 0x1C1C1E))
        case .starz: AnyShapeStyle(Color(hex: 0x111111))
        case .youtube: AnyShapeStyle(Color(hex: 0xFF0033))
        case .spotify: AnyShapeStyle(Color(hex: 0x1ED760))
        }
    }
}

extension Color {
    /// `Color(hex: 0xE50914)`.
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }

    /// `Color(hexString: "#e50914")`; gray when unreadable.
    init(hexString: String) {
        let digits = hexString.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        self.init(hex: UInt32(digits, radix: 16) ?? 0x333333)
    }
}
