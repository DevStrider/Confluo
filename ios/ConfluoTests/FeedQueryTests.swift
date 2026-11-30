// Checks how feed filters become /api/feed query parameters.
import XCTest
@testable import Confluo

final class FeedQueryTests: XCTestCase {
    func testQueryItems() throws {
        let cairo = try XCTUnwrap(TimeZone(identifier: "Africa/Cairo"))
        let query = FeedQuery(
            // 22:30 UTC on 2 Dec is 00:30 on 3 Dec in Cairo (UTC+2): the local day must win.
            from: utcDate(2026, 12, 2, 22, 30),
            to: utcDate(2026, 12, 3, 21, 0),
            platforms: [.mastodon, .instagram],
            authors: ["mastodon:2", "instagram:1"],
            timeZone: cairo
        )

        XCTAssertEqual(query.queryItems(), [
            URLQueryItem(name: "from", value: "2026-12-03"),
            URLQueryItem(name: "to", value: "2026-12-03"),
            URLQueryItem(name: "tz", value: "Africa/Cairo"),
            URLQueryItem(name: "platforms", value: "instagram,mastodon"),
            URLQueryItem(name: "authors", value: "instagram:1,mastodon:2"),
        ])
    }

    func testEmptyFiltersAreOmitted() throws {
        // (Not "UTC": Foundation reports that zone's identifier as "GMT".)
        let berlin = try XCTUnwrap(TimeZone(identifier: "Europe/Berlin"))
        let query = FeedQuery(timeZone: berlin)
        XCTAssertEqual(query.queryItems(), [URLQueryItem(name: "tz", value: "Europe/Berlin")])
    }
}
