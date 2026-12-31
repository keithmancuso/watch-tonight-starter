import Foundation
import Testing
@testable import WatchTonightKit

@Suite("AppSettings")
@MainActor
struct AppSettingsTests {
    @Test func defaultsWhenEmpty() {
        let settings = AppSettings(defaults: TestEnv.defaults())
        #expect(settings.apiBaseURL == AppSettings.defaultAPIBaseURL)
        #expect(settings.webAppURL == AppSettings.defaultWebAppURL)
        #expect(settings.selectedWatcher == .together)
        #expect(settings.appearance == .system && settings.appearance.colorScheme == nil)
        #expect(settings.refreshInterval == .seconds(60))
        #expect(settings.trailersInline && settings.chatEnabled && settings.useTVAppForAppleTV)
        #expect(settings.primaryCardAction == .details && settings.cardSize == .medium)
        #expect(!settings.showCountsInSidebar && !settings.dockBadgeAllWatchers)
    }

    @Test func writesThroughAndReloads() {
        let defaults = TestEnv.defaults()
        let settings = AppSettings(defaults: defaults)
        settings.selectedWatcher = .riley
        settings.appearance = .dark
        settings.refreshInterval = nil
        settings.cardSize = .large
        settings.chatEnabled = false
        #expect(settings.setAPIBaseURL(from: "https://example.convex.site/"))
        #expect(settings.setWebAppURL(from: ""))
        #expect(defaults.string(forKey: "selectedWatcher") == "riley")          // same key/raw value as the old tvOS app
        #expect(defaults.double(forKey: "refreshInterval") == 0)

        let reloaded = AppSettings(defaults: defaults)
        #expect(reloaded.selectedWatcher == .riley)
        #expect(reloaded.appearance == .dark && reloaded.appearance.colorScheme == .dark)
        #expect(reloaded.refreshInterval == nil)
        #expect(reloaded.cardSize == .large)
        #expect(!reloaded.chatEnabled)
        #expect(reloaded.apiBaseURL.absoluteString == "https://example.convex.site")
        #expect(reloaded.webAppURL == nil)
    }

    @Test func validation() {
        let settings = AppSettings(defaults: TestEnv.defaults())
        #expect(!settings.setAPIBaseURL(from: "ftp://nope"))
        #expect(!settings.setAPIBaseURL(from: "not a url"))
        #expect(!settings.setAPIBaseURL(from: "https://"))
        #expect(settings.apiBaseURL == AppSettings.defaultAPIBaseURL)
        #expect(!settings.setWebAppURL(from: "javascript:alert(1)"))
        #expect(AppSettings.validatedBaseURL("http://localhost:3000/") == URL(string: "http://localhost:3000"))
    }

    @Test func resetToDefaults() {
        let defaults = TestEnv.defaults()
        let settings = AppSettings(defaults: defaults)
        settings.selectedWatcher = .alex
        settings.dockBadgeEnabled = false
        settings.resetToDefaults()
        #expect(settings.selectedWatcher == .together && settings.dockBadgeEnabled)
        #expect(AppSettings(defaults: defaults).selectedWatcher == .together)
    }

    @Test func legacyWatcherKeyIsHonored() {
        let defaults = TestEnv.defaults()
        defaults.set("alex", forKey: "selectedWatcher")
        #expect(AppSettings(defaults: defaults).selectedWatcher == .alex)
    }
}
