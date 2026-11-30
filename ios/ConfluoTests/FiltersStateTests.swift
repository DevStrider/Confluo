// Checks how the filter sheet's choices become GET /api/feed parameters, in the device's time zone.
import XCTest
@testable import Confluo

@MainActor
final class FiltersStateTests: XCTestCase {
    private let cairo = TimeZone(identifier: "Africa/Cairo") ?? .gmt

    /// The query's parameters as a dictionary, e.g. ["from": "2026-12-03", "tz": "Africa/Cairo"].
    private func parameters(_ query: FeedQuery) -> [String: String] {
        Dictionary(uniqueKeysWithValues: query.queryItems().map { ($0.name, $0.value ?? "") })
    }

    func testAllPresetSendsNoDates() {
        let query = FiltersState().toQuery(tz: cairo, now: utcDate(2026, 12, 3, 10))

        XCTAssertEqual(parameters(query), ["tz": "Africa/Cairo"])
    }

    func testTodayPresetUsesLocalDay() {
        // 22:30 UTC on 2 Dec is already 00:30 on 3 Dec in Cairo (UTC+2).
        var filters = FiltersState()
        filters.preset = .today

        let query = filters.toQuery(tz: cairo, now: utcDate(2026, 12, 2, 22, 30))

        XCTAssertEqual(parameters(query), ["from": "2026-12-03", "to": "2026-12-03", "tz": "Africa/Cairo"])
    }

    func testLast7DaysInclusive() {
        // Today plus the six days before it: 27 Nov ... 3 Dec.
        var filters = FiltersState()
        filters.preset = .last7Days

        let query = filters.toQuery(tz: cairo, now: utcDate(2026, 12, 3, 10))

        XCTAssertEqual(parameters(query)["from"], "2026-11-27")
        XCTAssertEqual(parameters(query)["to"], "2026-12-03")
    }

    func testCustomRangeSendsBothDaysInOrder() {
        var filters = FiltersState()
        // Picked the "wrong" way round: the earlier day is still sent as `from`.
        filters.preset = .custom(from: utcDate(2026, 11, 20, 12), to: utcDate(2026, 11, 10, 12))

        let query = filters.toQuery(tz: cairo, now: utcDate(2026, 12, 3, 10))

        XCTAssertEqual(parameters(query)["from"], "2026-11-10")
        XCTAssertEqual(parameters(query)["to"], "2026-11-20")
    }

    func testPlatformsAndAuthorsAreSentToTheServer() {
        var filters = FiltersState()
        filters.setPlatform(.instagram, included: false)
        filters.authors = ["mastodon:109000000000000001"]

        let query = filters.toQuery(tz: cairo, now: utcDate(2026, 12, 3, 10))

        XCTAssertEqual(query.platforms, [.mastodon])
        XCTAssertEqual(query.authors, ["mastodon:109000000000000001"])
        XCTAssertEqual(query.timeZone, cairo)
    }

    func testPlatformTogglesNeverExcludeBothPlatforms() {
        var filters = FiltersState()
        filters.setPlatform(.instagram, included: false)
        filters.setPlatform(.mastodon, included: false)  // ignored: at least one platform stays on

        XCTAssertFalse(filters.includes(.instagram))
        XCTAssertTrue(filters.includes(.mastodon))

        filters.setPlatform(.instagram, included: true)  // both on again means "all platforms"
        XCTAssertEqual(filters.platforms, [])
    }

    func testActiveCount() {
        var filters = FiltersState()
        XCTAssertEqual(filters.activeCount, 0)

        filters.preset = .today
        XCTAssertEqual(filters.activeCount, 1)

        filters.setPlatform(.instagram, included: false)
        XCTAssertEqual(filters.activeCount, 2)

        // Authors count as one filter, however many are picked.
        filters.authors = ["mastodon:1", "instagram:2"]
        XCTAssertEqual(filters.activeCount, 3)

        filters = FiltersState()
        XCTAssertEqual(filters.activeCount, 0)
    }
}
