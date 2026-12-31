import Foundation
import Testing
@testable import WatchTonightKit

struct WatchTonightKeyTests {
    private func defaults() -> UserDefaults { UserDefaults(suiteName: "wt-key-\(UUID().uuidString)")! }

    @Test func aBuildWithoutTheKeyKeepsTheRememberedOne() {
        let d = defaults()
        #expect(WatchTonightKey.resolve(built: nil, defaults: d) == nil)
        #expect(WatchTonightKey.resolve(built: "one", defaults: d) == "one")
        #expect(WatchTonightKey.resolve(built: "", defaults: d) == "one")
        #expect(WatchTonightKey.resolve(built: "$(WT_API_KEY)", defaults: d) == "one")
        #expect(WatchTonightKey.resolve(built: "two", defaults: d) == "two")
        #expect(WatchTonightKey.resolve(built: nil, defaults: d) == "two")
    }

    @Test func theKeyGoesInTheHeaderOnlyWhenThereIsOne() {
        var request = URLRequest(url: URL(string: "https://example.convex.site/shows")!)
        request.addWatchTonightKey(nil)
        #expect(request.value(forHTTPHeaderField: "Authorization") == nil)
        request.addWatchTonightKey("abc")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer abc")
    }
}
