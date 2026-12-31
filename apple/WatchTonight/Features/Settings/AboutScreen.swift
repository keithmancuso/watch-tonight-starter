import SwiftUI
import WatchTonightKit

/// About (UI-SPEC §10): icon, version, tagline, links, Copy Diagnostics. Standalone window on macOS, pushed on iOS.
struct AboutScreen: View {
    @Environment(AppSettings.self) private var settings
    @State private var imageCacheBytes: Int?
    @State private var copied = false

    var body: some View {
        ScrollView {
            VStack(spacing: WTSpacing.lg) {
                AppIconImage(size: AppIconImage.aboutSize)
                    .padding(.top, WTSpacing.lg)
                VStack(spacing: WTSpacing.xs) {
                    Text("Watch Tonight")
                        .font(.title2.bold())
                    Text(verbatim: "Version \(Diagnostics.version)")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                Text("All your streaming shows in one place.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                links
                Text("No third-party dependencies.")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                Button {
                    Clipboard.copy(Diagnostics.text(settings: settings, imageCacheBytes: imageCacheBytes))
                    copied = true
                } label: {
                    Label(copied ? "Copied" : "Copy Diagnostics", systemImage: copied ? "checkmark" : "doc.on.doc")
                        .contentTransition(.symbolEffect(.replace))
                }
                .buttonStyle(.bordered)
                .accessibilityHint(Text("Copies version, OS, API host, and cache size"))
            }
            .frame(maxWidth: 360)
            .frame(maxWidth: .infinity)
            .padding(WTSpacing.xxl)
        }
        .navigationTitle("About")
        .task {
            imageCacheBytes = await ImageLoader.shared.diskCacheSizeBytes()
        }
    }

    private var links: some View {
        VStack(spacing: WTSpacing.sm) {
            Link("Built by Watch Tonight", destination: Diagnostics.authorURL)
            Link(destination: settings.apiBaseURL) {
                Text(verbatim: "Convex backend · \(settings.apiBaseURL.host() ?? settings.apiBaseURL.absoluteString)")
            }
        }
        .font(.subheadline)
        .tint(WTColor.brand)
        .wtLinkPointer()
    }
}
