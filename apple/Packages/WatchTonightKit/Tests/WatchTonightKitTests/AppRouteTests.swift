import Foundation
import Testing
@testable import WatchTonightKit

@Suite("AppRoute")
struct AppRouteTests {
    @Test(arguments: ["home", "watching", "next", "done", "chat", "search"])
    func customSchemeTabRoundTrips(name: String) throws {
        let route = AppRoute.tab(name)
        #expect(route.url.absoluteString == "watchtonight://tab/\(name)")
        #expect(AppRoute(url: route.url) == route)
        #expect(AppRoute(url: URL(string: "watchtonight://tab/\(name.uppercased())")!) == route)
    }

    /// Web tabs the app shares with the web app, by the web app's name (`Dashboard.tsx` `View`).
    @Test(arguments: ["watching", "next", "done", "chat"])
    func sharedWebTabRoundTrips(name: String) throws {
        let route = AppRoute.tab(name)
        #expect(AppRoute(url: URL(string: "https://tv.example.com/?tab=\(name)")!) == route)
        #expect(route.webURL.absoluteString == "https://tv.example.com/?tab=\(name)")
    }

    /// The retired swipe deck (`recommended`) and What's New (`new`, removed 2026-12-29) are no longer routes.
    @Test func retiredTabsAreRejected() {
        #expect(AppRoute(url: URL(string: "https://tv.example.com/?tab=recommended")!) == nil)
        #expect(AppRoute(url: URL(string: "https://tv.example.com/?tab=new")!) == nil)
        #expect(AppRoute(url: URL(string: "watchtonight://tab/recommended")!) == nil)
        #expect(AppRoute(url: URL(string: "watchtonight://tab/new")!) == nil)
    }

    /// Home exists only natively: no web `?tab=home`, and its web equivalent is the web root.
    @Test func homeIsCustomSchemeOnly() {
        #expect(AppRoute(url: URL(string: "https://tv.example.com/?tab=home")!) == nil)
        #expect(AppRoute.tab("home").webURL.absoluteString == "https://tv.example.com/")
        #expect(AppRoute(url: URL(string: "watchtonight://tab/home")!) == .tab("home"))
        #expect(AppRoute.tab("home").url.absoluteString == "watchtonight://tab/home")
    }

    /// Search exists only natively: no web `?tab=search`, and its web equivalent is the web root.
    @Test func searchIsCustomSchemeOnly() {
        #expect(AppRoute(url: URL(string: "https://tv.example.com/?tab=search")!) == nil)
        #expect(AppRoute.tab("search").webURL.absoluteString == "https://tv.example.com/")
        #expect(AppRoute(url: URL(string: "watchtonight://tab/search")!) == .tab("search"))
    }

    @Test func unknownTabIsRejected() {
        #expect(AppRoute(url: URL(string: "watchtonight://tab/settings")!) == nil)
        #expect(AppRoute(url: URL(string: "watchtonight://tab/")!) == nil)
        #expect(AppRoute(url: URL(string: "watchtonight://nope/x")!) == nil)
        #expect(AppRoute(url: URL(string: "https://example.com/?tab=new")!) == nil)
        #expect(AppRoute(url: URL(string: "https://tv.example.com/?tab=bogus")!) == nil)
        #expect(AppRoute(url: URL(string: "https://tv.example.com/about")!) == nil)
    }

    @Test func webRootIsWatching() {
        #expect(AppRoute(url: URL(string: "https://tv.example.com/")!) == .tab("watching"))
        #expect(AppRoute(url: URL(string: "https://tv.example.com")!) == .tab("watching"))
        #expect(AppRoute(url: URL(string: "https://tv.example.com/")!) == .tab("watching"))
    }

    @Test func showRoundTripsWithSpecialCharacters() throws {
        let ref = ShowRef(id: "k17abc", service: "netflix", title: "Schitt's Creek & Friends? #1 / Two")
        let route = AppRoute.show(ref)
        let url = route.url
        #expect(url.scheme == "watchtonight" && url.host() == "show")
        #expect(AppRoute(url: url) == route)
        let printed = url.absoluteString
        #expect(printed.hasPrefix("watchtonight://show?id=k17abc&service=netflix&title="))
        #expect(!printed.contains(" "))
    }

    @Test func showWithoutIDOmitsQueryItem() throws {
        let route = AppRoute.show(ShowRef(id: "", service: "max", title: "Rooster"))
        #expect(route.url.absoluteString == "watchtonight://show?service=max&title=Rooster")
        #expect(AppRoute(url: route.url) == route)
    }

    @Test func webShowPathParsesAndMatchesShowRefWebURL() throws {
        let ref = ShowRef(id: "", service: "disney", title: "Shōgun (2024)")
        let web = ref.webURL
        #expect(web.absoluteString == "https://tv.example.com/show/disney/Sh%C5%8Dgun%20(2024)")
        #expect(AppRoute(url: web) == .show(ref))
        #expect(AppRoute.show(ref).webURL == web)
        let withID = URL(string: "https://tv.example.com/show/max/Rooster?id=abc")!
        #expect(AppRoute(url: withID) == .show(ShowRef(id: "abc", service: "max", title: "Rooster")))
        #expect(AppRoute(url: URL(string: "https://tv.example.com/show/max")!) == nil)
    }

    @Test func showRequiresServiceAndTitle() {
        #expect(AppRoute(url: URL(string: "watchtonight://show?id=abc")!) == nil)
        #expect(AppRoute(url: URL(string: "watchtonight://show?service=max&title=")!) == nil)
    }
}
