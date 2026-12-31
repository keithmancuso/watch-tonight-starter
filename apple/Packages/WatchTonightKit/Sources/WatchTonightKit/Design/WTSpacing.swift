import CoreGraphics

public enum WTSpacing {
    public static let xxs: CGFloat = 2
    public static let xs: CGFloat = 4
    public static let sm: CGFloat = 8
    public static let md: CGFloat = 12
    public static let lg: CGFloat = 16
    public static let xl: CGFloat = 20
    public static let xxl: CGFloat = 24
    public static let xxxl: CGFloat = 32

    /// Grid gutter per platform (computed: §4 rule 5).
    public static var gridGutter: CGFloat {
        #if os(tvOS)
        48
        #elseif os(macOS)
        16
        #else
        12
        #endif
    }
}
