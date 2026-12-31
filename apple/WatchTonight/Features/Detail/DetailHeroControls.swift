#if os(visionOS)
import SwiftUI
import WatchTonightKit

/// Hero top bar (UI-SPEC §6.5). visionOS has no `GlassEffectContainer`; each control gets its own
/// `glassBackgroundEffect` through the Kit `wtGlass` wrapper. Whole-file platform alternative.
struct DetailHeroControls: View {
    let showsClose: Bool
    let hasNewEpisodes: Bool
    let navigation: DetailNavigationActions
    let close: @MainActor () -> Void

    var body: some View {
        HStack(spacing: WTSpacing.sm) {
            if showsClose {
                DetailHeroButton(title: "Close", systemImage: "xmark", action: close)
                    .wtGlass(in: Circle())
            }
            Spacer(minLength: 0)
            if hasNewEpisodes { NewEpisodesBadge() }
            HStack(spacing: 0) {
                DetailHeroButton(title: "Previous show", systemImage: "chevron.left", action: navigation.previous)
                DetailHeroButton(title: "Next show", systemImage: "chevron.right", action: navigation.next)
            }
            .wtGlass(in: Capsule())
        }
    }
}
#else
import SwiftUI
import WatchTonightKit

/// Hero top bar (UI-SPEC §6.5): Close (iPhone cover only), `NewEpisodesBadge`, prev/next chevrons, all inside one
/// `GlassEffectContainer`. SPEC-DEVIATION: the chevrons share one capsule instead of `glassEffectUnion` so the
/// same layout works on visionOS (which lacks the union API).
struct DetailHeroControls: View {
    let showsClose: Bool
    let hasNewEpisodes: Bool
    let navigation: DetailNavigationActions
    let close: @MainActor () -> Void

    var body: some View {
        GlassEffectContainer(spacing: WTSpacing.sm) {
            HStack(spacing: WTSpacing.sm) {
                if showsClose {
                    DetailHeroButton(title: "Close", systemImage: "xmark", action: close)
                        .wtGlass(in: Circle())
                }
                Spacer(minLength: 0)
                if hasNewEpisodes { NewEpisodesBadge() }
                HStack(spacing: 0) {
                    DetailHeroButton(title: "Previous show", systemImage: "chevron.left", action: navigation.previous)
                    DetailHeroButton(title: "Next show", systemImage: "chevron.right", action: navigation.next)
                }
                .wtGlass(in: Capsule())
            }
        }
    }
}
#endif

/// 36 pt icon button used inside the hero glass group; disabled (not hidden) at the ends of the pager.
struct DetailHeroButton: View {
    let title: LocalizedStringKey
    let systemImage: String
    let action: (() -> Void)?

    var body: some View {
        Button {
            action?()
        } label: {
            Image(systemName: systemImage)
                .font(.body.weight(.semibold))
                .frame(width: 36, height: 36)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(action == nil)
        .accessibilityLabel(Text(title))
    }
}
