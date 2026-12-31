/// What a list screen tells `PlatformToolbarItems` about itself.
nonisolated struct ToolbarContext: Hashable, Sendable {
    var tab: AppTab
    var allowsRefresh: Bool = true
}
