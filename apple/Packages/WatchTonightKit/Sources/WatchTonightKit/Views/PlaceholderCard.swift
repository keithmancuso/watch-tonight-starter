import SwiftUI

/// Redacted loading card/row with a 0.55 ↔ 1.0 pulse (static under Reduce Motion). Hidden from
/// VoiceOver — the grid exposes one "Loading shows" label instead (UI-SPEC §11).
public struct PlaceholderCard: View {
    public enum Style: Sendable { case card, row }

    private let style: Style
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(style: Style = .card) { self.style = style }

    /// The pulse is driven by a `TimelineView`, never by `withAnimation(.repeatForever)`: a repeat-forever
    /// transaction started in `onAppear` can leak into later presentations (sheets / full-screen covers) and
    /// leave them stuck mid-transition.
    public var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: reduceMotion)) { context in
            Group {
                switch style {
                case .card: card
                case .row: row
                }
            }
            .redacted(reason: .placeholder)
            .opacity(Self.pulseOpacity(at: context.date, reduceMotion: reduceMotion))
        }
        .accessibilityHidden(true)
    }

    /// 1.0 ↔ 0.55 ease-in-out pulse with a 2.4 s period (static 1.0 under Reduce Motion).
    static func pulseOpacity(at date: Date, reduceMotion: Bool) -> Double {
        guard !reduceMotion else { return 1 }
        let t = date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 2.4) / 2.4
        let eased = 0.5 - 0.5 * cos(t * 2 * .pi)          // 0 → 1 → 0, smooth
        return 1 - 0.45 * eased
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: WTSpacing.sm) {
            RoundedRectangle(cornerRadius: WTRadius.card, style: .continuous)
                .fill(WTColor.muted)
                .aspectRatio(16 / 9, contentMode: .fit)
            bar(widthFraction: 0.8, height: 14)
            bar(widthFraction: 0.45, height: 10)
        }
    }

    private var row: some View {
        HStack(spacing: WTSpacing.md) {
            RoundedRectangle(cornerRadius: WTRadius.thumb, style: .continuous)
                .fill(WTColor.muted)
                .frame(width: 64, height: 36)
            VStack(alignment: .leading, spacing: WTSpacing.xs) {
                bar(widthFraction: 0.6, height: 14)
                bar(widthFraction: 0.35, height: 10)
            }
            Spacer(minLength: 0)
        }
        .frame(minHeight: 56)
    }

    private func bar(widthFraction: CGFloat, height: CGFloat) -> some View {
        GeometryReader { proxy in
            Capsule().fill(WTColor.muted).frame(width: proxy.size.width * widthFraction, height: height)
        }
        .frame(height: height)
    }
}
