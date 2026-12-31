import CoreGraphics

/// 1920×1080 layout constants for the tvOS app (UI-SPEC §9).
enum TVLayout {
    static let safeHorizontal: CGFloat = 80
    static let safeVertical: CGFloat = 60
    static let contentTopClearance: CGFloat = 40

    // Grid
    static let gridColumns = 4
    static let cardWidth: CGFloat = 400
    static let cardHeight: CGFloat = 225
    static let gridGutter: CGFloat = 48
    static let gridRowGap: CGFloat = 56
    static let cardRadius: CGFloat = 16
    static let titleBlockHeight: CGFloat = 72
    static let prefetchCount = 12

    // Done rows
    static let doneRowWidth: CGFloat = 856
    static let doneRowHeight: CGFloat = 84
    static let doneRowRadius: CGFloat = 14
    static let doneRowGap: CGFloat = 12
    static let doneThumbWidth: CGFloat = 112
    static let doneThumbHeight: CGFloat = 63

    // Detail carousel (Apple TV app-style full-bleed cards; neighbours peek `detailCardInset - detailCardGap` = 70)
    static let detailCardWidth: CGFloat = 1700
    static let detailCardHeight: CGFloat = 940
    static let detailCardRadius: CGFloat = 28
    static let detailCardGap: CGFloat = 40
    static let detailCardInset: CGFloat = 110
    static let detailCardInsetText: CGFloat = 64
    static let detailTextWidth: CGFloat = 1100
    static let detailActionGap: CGFloat = 16
    static let detailPrimaryButtonWidth: CGFloat = 340
    static let detailSecondaryButtonWidth: CGFloat = 300
    static let detailMenuButtonWidth: CGFloat = 260

    // Who's Watching
    static let watcherTile: CGFloat = 400
    static let watcherTileGap: CGFloat = 64

    static let noticeTop: CGFloat = 140

    /// Apple TV 4K renders points at 2×: request artwork at twice the point width.
    static func pixels(forWidth width: CGFloat) -> Int { Int(width * 2) }
}
