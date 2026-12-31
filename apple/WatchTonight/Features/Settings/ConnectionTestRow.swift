import SwiftUI
import WatchTonightKit

/// "Test" → `AppSettings.testConnection()` → "OK · 423 shows · 184 ms" or the error text (UI-SPEC §10).
struct ConnectionTestRow: View {
    @Environment(AppSettings.self) private var settings
    @State private var report: AppSettings.ConnectionReport?
    @State private var isTesting = false

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: WTSpacing.xxs) {
                Text("Connection")
                if let report {
                    resultText(report)
                        .font(.footnote)
                        .monospacedDigit()
                        .accessibilityLabel(Text(verbatim: spoken(report)))
                }
            }
            Spacer()
            if isTesting {
                ProgressView()
                    .controlSize(.small)
                    .accessibilityLabel(Text("Testing connection"))
            } else {
                Button("Test") { Task { await test() } }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .accessibilityHint(Text("Fetches the show list from the API base URL"))
            }
        }
        .onChange(of: settings.apiBaseURL) { _, _ in report = nil }
    }

    private func test() async {
        isTesting = true
        defer { isTesting = false }
        report = await settings.testConnection()
    }

    @ViewBuilder
    private func resultText(_ report: AppSettings.ConnectionReport) -> some View {
        switch report {
        case .ok(let count, let ms):
            Label {
                Text(verbatim: "OK · \(Formatting.showCount(count)) · \(Formatting.milliseconds(ms))")
            } icon: {
                Image(systemName: "checkmark.circle.fill")
            }
            .foregroundStyle(WTColor.positive)
        case .failed(let message):
            Label(message, systemImage: "xmark.circle.fill")
                .foregroundStyle(WTColor.negative)
        }
    }

    private func spoken(_ report: AppSettings.ConnectionReport) -> String {
        switch report {
        case .ok(let count, let ms): "Connection OK. \(Formatting.showCount(count)) in \(Formatting.milliseconds(ms))"
        case .failed(let message): "Connection failed. \(message)"
        }
    }
}
