import SwiftUI

/// 8 pt service color dot. Decorative — always paired with a name (`ServiceLabel`) for VoiceOver.
public struct ServiceDot: View {
    private let service: StreamingService
    private let size: CGFloat

    public init(_ service: StreamingService, size: CGFloat = 8) {
        self.service = service
        self.size = size
    }

    public var body: some View {
        Circle()
            .fill(service.color)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}
