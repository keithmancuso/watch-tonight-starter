import Foundation

extension DeepLinkResolver {
    /// Opens the service carrying a game, reusing the per-service show table (§3.9) so every platform gets the
    /// same app/web/App Store handling as shows. Peacock and Paramount+ open their live sports pages; the other
    /// services search their app for the option's query ("Knicks Pacers" on Prime Video, "NHL" on HBO Max).
    public static func plan(for option: SportsWatchOption, in game: SportsGame, platform: DeepLinkPlatform = .current) -> DeepLinkPlan? {
        let service = option.streamingService
        let usesHubPage = service == .peacock || service == .paramount
        let query = option.query?.trimmingCharacters(in: .whitespacesAndNewlines)
        let standIn = Show(
            id: "sports-\(game.id)-\(option.service)",
            creationTime: 0,
            title: (query?.isEmpty == false ? query : nil) ?? game.title,
            service: option.service,
            appUrl: usesHubPage ? option.url : nil
        )
        guard var resolved = Self.plan(for: standIn, platform: platform) else { return nil }
        resolved.label = "Watch on \(service.appName)"
        return resolved
    }
}
