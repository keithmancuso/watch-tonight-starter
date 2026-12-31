import Foundation
import Testing
@testable import WatchTonightKit

@Suite("Decoding")
struct DecodingTests {
    @Test func liveFixtureDecodesEveryRow() throws {
        let shows = try Fixtures.liveShows()
        #expect(shows.count == 46)
        #expect(shows.allSatisfy { !$0.id.isEmpty && !$0.title.isEmpty })
        #expect(shows.contains { $0.thumbnailUrl.isEmpty })
        #expect(shows.contains { $0.thumbnailUrl.contains("/v2/https://") })
        #expect(shows.count { $0.title == "The Boroughs" && $0.service == "netflix" } == 2)
    }

    @Test func strayServiceBecomesUnknownWithCapitalizedName() throws {
        let shows = try Fixtures.liveShows()
        let tipToe = try #require(shows.first { $0.service == "next" })
        #expect(tipToe.streamingService == .unknown("next"))
        #expect(tipToe.streamingService.displayName == "Next")
        #expect(StreamingService(rawID: "appletv").displayName == "Apple TV+")
        #expect(StreamingService.known.count == 9)
    }

    @Test func absentStatusIsWatching() throws {
        let shows = try Fixtures.liveShows()
        let schitts = try #require(shows.first { $0.title == "Schitt's Creek" })
        #expect(schitts.statusRaw == nil)
        #expect(schitts.status == nil)
        #expect(schitts.effectiveStatus == .watching)
        #expect(schitts.effectiveWatcher == .together)
        #expect(schitts.effectiveIsStarred)
    }

    @Test func unknownStatusAndWatcherAreExcludedAndCounted() throws {
        let shows = try Fixtures.liveShows()
        let unknownStatus = try #require(shows.first { $0.id == "zz_unknown_status_row" })
        let unknownWatcher = try #require(shows.first { $0.id == "zz_unknown_watcher_row" })
        #expect(unknownStatus.hasUnknownStatus)
        #expect(unknownStatus.status == nil && unknownStatus.statusRaw == "paused")
        #expect(unknownWatcher.hasUnknownWatcher)
        for watcher in Watcher.allCases {
            let lists = ShowLists(shows: shows, watcher: watcher)
            #expect(lists.excludedUnknownCount == 2)
            let all = ListTab.allCases.flatMap { lists.detailSequence(for: $0) }
            #expect(!all.contains { $0.id == unknownStatus.id || $0.id == unknownWatcher.id })
        }
    }

    @Test func lenientArraySkipsMalformedRow() throws {
        let json = """
        [
          {"_id":"a","_creationTime":1,"title":"A","service":"netflix","thumbnailUrl":"","progress":"","hasNewEpisodes":false},
          {"_id":"b","_creationTime":2,"title":"B","service":"max","thumbnailUrl":"","progress":"","hasNewEpisodes":"yes"},
          {"_id":"c","_creationTime":"nope","title":"C","service":"max"},
          {"_id":"d","_creationTime":4,"title":"D","service":"prime"}
        ]
        """
        let shows = try LenientArray.decode(Show.self, from: Data(json.utf8))
        #expect(shows.map(\.id) == ["a", "d"])
        #expect(shows[1].thumbnailUrl == "" && shows[1].progress == "" && shows[1].hasNewEpisodes == false)
    }

    /// F16: a schema break that kills every row is an error, not an empty list; an empty array is still fine.
    @Test func lenientArrayThrowsWhenEveryRowFails() throws {
        let allBad = """
        [{"_id":"a","_creationTime":"nope","title":"A","service":"netflix"},{"_id":"b","title":"B"}]
        """
        #expect(throws: APIError.self) { try LenientArray.decode(Show.self, from: Data(allBad.utf8)) }
        do {
            _ = try LenientArray.decode(Show.self, from: Data(allBad.utf8))
        } catch let error as APIError {
            guard case .decoding(let description, _) = error else { Issue.record("expected .decoding"); return }
            #expect(description.hasPrefix("All 2 Show rows failed to decode"))
        }
        #expect(try LenientArray.decode(Show.self, from: Data("[]".utf8)).isEmpty)
    }

    /// F19: users never see the raw DecodingError dump.
    @Test func decodingErrorDescriptionIsUserFacing() {
        let raw = "typeMismatch(Swift.Double, Swift.DecodingError.Context(codingPath: [...]))"
        #expect(APIError.decoding(description: raw, snippet: "{...}").errorDescription == "Couldn't read the server response.")
        #expect(APIError.decoding(description: raw, snippet: "").errorDescription?.contains("typeMismatch") == false)
    }

    @Test func roundTripPreservesRawValues() throws {
        let shows = try Fixtures.liveShows()
        let data = try JSONCoding.encoder().encode(shows)
        let again = try JSONCoding.decoder().decode([Show].self, from: data)
        #expect(again == shows)
        let paused = try #require(again.first { $0.id == "zz_unknown_status_row" })
        #expect(paused.statusRaw == "paused")
        let object = try #require(try JSONSerialization.jsonObject(with: data) as? [[String: Any]])
        #expect(object.first?["_id"] != nil && object.first?["_creationTime"] != nil)
        #expect(object.allSatisfy { $0["statusRaw"] == nil && $0["watcherRaw"] == nil })
    }

    @Test func serviceMetaParsesBothISOForms() throws {
        let meta = try Fixtures.liveMeta()
        #expect(meta.count == 8)
        let fractional = try #require(meta.first { $0.lastScraped.hasSuffix(".000Z") })
        let plain = try #require(meta.first { $0.lastScraped == "2026-03-30T04:43:10Z" })
        #expect(fractional.lastScrapedDate != nil)
        #expect(plain.lastScrapedDate != nil)
        #expect(!plain.isError && plain.streamingService == .disney)
        let bad = ServiceMetaRecord(id: "x", creationTime: 0, service: "max", lastScraped: "yesterday", status: "error", error: "boom")
        #expect(bad.lastScrapedDate == nil && bad.isError)
    }

    @Test func statusPatchOnStarredShowSendsIsStarredFalseAndNoID() throws {
        let starred = Show.make("s1", title: "Severance", status: .watching, starred: true)
        let patch = ShowPatch.status(.completed, for: starred)
        #expect(patch.isStarred == false)
        #expect(ShowPatch.status(.upNext, for: starred).isStarred == nil)
        #expect(ShowPatch.status(.completed, for: Show.make("s2", status: .watching)).isStarred == nil)
        let data = try JSONCoding.encoder().encode(ShowPatchRequest(patches: [patch]))
        let body = String(decoding: data, as: UTF8.self)
        #expect(body == #"{"patches":[{"isStarred":false,"service":"netflix","status":"completed","title":"Severance"}]}"#)
        #expect(!body.contains("\"id\""))
    }

    @Test func patchFieldsAndWrapperShape() throws {
        let show = Show.make("x", title: "X", service: "max")
        #expect(ShowPatch.watcher(.riley, for: show).field == .watcher)
        #expect(ShowPatch.starred(true, for: show).field == .star)
        #expect(ShowPatch.status(.upNext, for: show).field == .status)
        let data = try JSONCoding.encoder().encode(ShowPatchRequest(patches: [.watcher(.alex, for: show), .starred(true, for: show)]))
        #expect(String(decoding: data, as: UTF8.self) == #"{"patches":[{"service":"max","title":"X","watcher":"alex"},{"isStarred":true,"service":"max","title":"X"}]}"#)
    }

    @Test func returnDatePatchSetsAndClears() throws {
        let show = Show.make("x", title: "X", service: "appletv", status: .waitingForNextSeason, airDate: "2026-11-05", code: "S3 E1")
        let set = ShowPatch.returnDate("2027-01-17", for: show)
        #expect(set.field == .returnDate)
        let data = try JSONCoding.encoder().encode(ShowPatchRequest(patches: [set, .returnDate(nil, for: show)]))
        #expect(String(decoding: data, as: UTF8.self) == #"{"patches":[{"nextEpisodeAirDate":"2027-01-17","nextEpisodeCode":"","service":"appletv","title":"X"},{"nextEpisodeAirDate":"","nextEpisodeCode":"","service":"appletv","title":"X"}]}"#)
    }

    @Test func derivedValues() throws {
        let shows = try Fixtures.liveShows()
        let darkMatter = try #require(shows.first { $0.title == "Dark Matter" })
        #expect(darkMatter.nextEpisodeDate != nil)
        #expect(darkMatter.nextEpisodeSummary?.hasPrefix("Next: S2 E2 · ") == true)
        let rt = try #require(shows.first { $0.progress.hasPrefix("RT: ") && $0.progress.contains("·") })
        #expect(rt.ratingPercent != nil)
        #expect(rt.progressSpoken.hasSuffix("percent on Rotten Tomatoes"))
        #expect(Show.make("p", progress: "S2 E5").progressSpoken == "Season 2, Episode 5")
        #expect(Show.make("p", progress: "").displayProgress == nil)
        #expect(Show.make("p", progress: "Not started").displayProgress == nil)
        #expect(Show.make("p", progress: "RT: 95%").ratingPercent == 95)
        #expect(Show.make("p", progress: "MC: 77").ratingPercent == nil)
        let flixster = try #require(shows.first { $0.thumbnailUrl.contains("/v2/https://") })
        #expect(flixster.thumbnailURL?.absoluteString == flixster.thumbnailUrl)
        #expect(Show.make("e").thumbnailURL == nil)
        #expect(Show.make("e", created: 5_000).statusChangedSortKey == 5_000)
        #expect(darkMatter.ref == ShowRef(id: darkMatter.id, service: "appletv", title: "Dark Matter"))
    }

    @Test func apiErrorMapping() {
        #expect(APIError(transportError: URLError(.notConnectedToInternet)) == .offline)
        #expect(APIError(transportError: URLError(.cancelled)) == .cancelled)
        #expect(APIError(transportError: CancellationError()) == .cancelled)
        #expect(APIError.httpStatus(503, message: nil).isRetryable)
        #expect(!APIError.httpStatus(409, message: "nope").isRetryable)
        #expect(APIError.httpStatus(409, message: "Star limit").errorDescription == "Star limit")
        #expect(JSONCoding.errorMessage(from: Data(#"{"ok":false,"error":"Star limit"}"#.utf8)) == "Star limit")
        #expect(JSONCoding.errorMessage(from: Data(#"{"code":"Server Error"}"#.utf8)) == nil)
        #expect(WatchTonightAPI(baseURL: URL(string: "https://x.convex.site")!).endpoint("shows").absoluteString == "https://x.convex.site/shows")
        #expect(WatchTonightAPI(baseURL: URL(string: "https://x.convex.site/")!).endpoint("update-shows").absoluteString == "https://x.convex.site/update-shows")
    }
}
