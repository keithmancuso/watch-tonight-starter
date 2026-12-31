import SwiftUI

/// Dot + service name in `.secondary` (UI-SPEC §3: brand-filled pills exist only inside dark artwork overlays).
public struct ServiceLabel: View {
    private let service: StreamingService

    public init(_ show: Show) { service = show.streamingService }
    public init(service: StreamingService) { self.service = service }

    public var body: some View {
        HStack(spacing: WTSpacing.xs + 2) {
            ServiceDot(service)
            Text(service.displayName)
                .lineLimit(1)
        }
        .font(WTFont.meta)
        .foregroundStyle(.secondary)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(service.displayName))
    }
}
