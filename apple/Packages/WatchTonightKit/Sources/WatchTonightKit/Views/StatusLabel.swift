import SwiftUI

/// Status glyph + name in `.secondary`. Never color-only (UI-SPEC §13).
public struct StatusLabel: View {
    private let status: ShowStatus

    public init(_ status: ShowStatus) { self.status = status }

    public var body: some View {
        Label(status.displayName, systemImage: status.systemImage)
            .font(WTFont.meta)
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .accessibilityLabel(Text("Status: \(status.displayName)"))
    }
}
