import Foundation
import Testing
@testable import WatchTonightKit

@Suite("TV remote")
struct TVRemoteTests {
    @Test func privateAddresses() {
        #expect(LocalNetworkAddress.isPrivate("192.168.1.50"))
        #expect(LocalNetworkAddress.isPrivate("10.0.0.2"))
        #expect(LocalNetworkAddress.isPrivate("172.20.1.1"))
        #expect(!LocalNetworkAddress.isPrivate("172.32.1.1"))
        #expect(!LocalNetworkAddress.isPrivate("8.8.8.8"))
        #expect(!LocalNetworkAddress.isPrivate("tv.example.com"))
        #expect(!LocalNetworkAddress.isPrivate("192.168.1"))
        #expect(!LocalNetworkAddress.isPrivate("192.168.1.300"))
    }

    @Test func netflixShowGetsDeepLinkThenApp() {
        var show = Show.make("x", title: "Dept Q", service: "netflix")
        show.appUrl = "https://www.netflix.com/title/81627130"
        let launches = SamsungTVApps.launches(for: show)
        #expect(launches.first?.appID == "3201907018807")
        #expect(launches.first?.metaTag?.hasPrefix("m=81627130&") == true)
        #expect(launches[1] == .init(appID: "3201907018807", metaTag: nil, appName: "Netflix"))
        #expect(launches.last == .init(appID: "11101200001", metaTag: nil, appName: "Netflix"))
    }

    @Test func huluLinkOpensHuluNotDisney() {
        var show = Show.make("x", title: "Shogun", service: "disney")
        show.appUrl = "https://www.hulu.com/series/shogun-1234"
        #expect(SamsungTVApps.launches(for: show).first?.appName == "Hulu")
    }

    @Test func showWithoutLinkOpensApp() {
        let show = Show.make("x", title: "Slow Horses", service: "appletv")
        #expect(SamsungTVApps.launches(for: show) == [.init(appID: "3201807016597", metaTag: nil, appName: "Apple TV")])
    }

    @Test func youtubeVideo() {
        let launches = SamsungTVApps.launches(appKey: "youtube", url: "https://www.youtube.com/watch?v=dQw4w9WgXcQ")
        #expect(launches.first?.metaTag == "v=dQw4w9WgXcQ")
    }

    @Test func unknownServiceHasNoLaunch() {
        #expect(SamsungTVApps.launches(for: Show.make("x", title: "A", service: "recommendations")).isEmpty)
    }
}
