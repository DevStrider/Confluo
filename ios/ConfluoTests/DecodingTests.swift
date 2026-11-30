// Checks that the Codable models decode every example in docs/API.md (copied into Fixtures/).
import XCTest
@testable import Confluo

final class DecodingTests: XCTestCase {
    private func decode<T: Decodable>(_ type: T.Type, _ fixture: String) throws -> T {
        try JSONCoding.decoder.decode(T.self, from: Fixture.data(fixture))
    }

    func testDecodesPostExample() throws {
        let page = try decode(FeedPage.self, "FeedPage")
        let post = try XCTUnwrap(page.posts.first)

        XCTAssertEqual(post.id, "1842")
        XCTAssertEqual(post.platform, .instagram)
        XCTAssertEqual(post.platformPostId, "17900000000000001")
        XCTAssertEqual(post.author.handle, "confluo_demo")
        XCTAssertEqual(post.author.avatarUrl?.absoluteString, "https://media.example.invalid/avatar/1.jpg")
        XCTAssertNil(post.contentWarning)
        XCTAssertFalse(post.sensitive)
        XCTAssertNil(post.boostedBy)
        XCTAssertNil(post.editedAt)
        XCTAssertEqual(post.createdAt, utcDate(2026, 12, 2, 18, 4, 11))

        XCTAssertEqual(post.media.count, 2)
        XCTAssertEqual(post.media.first?.type, .image)
        // An unavailable video: no file URL, only a preview.
        XCTAssertEqual(post.media.last?.type, .video)
        XCTAssertNil(post.media.last?.url)
        XCTAssertNotNil(post.media.last?.previewUrl)

        let boosted = try XCTUnwrap(page.posts.last)
        XCTAssertEqual(boosted.contentWarning, "TV spoilers")
        XCTAssertTrue(boosted.sensitive)
        XCTAssertEqual(boosted.boostedBy, "@confluo@mastodon.social")
        XCTAssertEqual(boosted.editedAt, utcDate(2026, 12, 2, 18, 1, 30))
        XCTAssertEqual(boosted.media.first?.type, .gif)
        XCTAssertEqual(boosted.media.first?.altText, "A cat waving")
        XCTAssertEqual(page.nextCursor, "eyJjIjoiMjAyNi0xMi0wMlQxNzo1OTowMC4wMDBaIiwiaSI6MTg0MX0")
    }

    func testFractionalSecondsAreKept() throws {
        let accounts = try decode(AccountsResponse.self, "AccountsResponse").accounts
        let lastSynced = try XCTUnwrap(accounts.first?.lastSyncedAt)
        XCTAssertEqual(lastSynced.timeIntervalSince1970,
                       utcDate(2026, 12, 3, 10, 15, 2, ms: 120).timeIntervalSince1970,
                       accuracy: 0.0005)
    }

    func testDecodesAccountExamples() throws {
        let accounts = try decode(AccountsResponse.self, "AccountsResponse").accounts
        XCTAssertEqual(accounts.map(\.platform), [.instagram, .mastodon])
        XCTAssertEqual(accounts[0].status, .ok)
        XCTAssertEqual(accounts[0].displayName, "Confluo")
        XCTAssertNotNil(accounts[0].tokenExpiresAt)
        XCTAssertEqual(accounts[1].status, .reauthRequired)
        XCTAssertNil(accounts[1].lastSyncedAt)
        XCTAssertNil(accounts[1].tokenExpiresAt)

        let complete = try decode(ConnectResult.self, "ConnectCompleteResponse")
        XCTAssertEqual(complete.account.handle, "@confluo@mastodon.social")
        XCTAssertFalse(complete.replacedPrevious)

        let start = try decode(ConnectStartResponse.self, "ConnectStartResponse")
        XCTAssertEqual(start.authorizeUrl.host(), "mastodon.social")
    }

    func testDecodesRefreshAndDiagnosticsExamples() throws {
        let refresh = try decode(RefreshResult.self, "RefreshResult")
        XCTAssertEqual(refresh.startedAt, utcDate(2026, 12, 3, 10, 15, 1, ms: 700))
        XCTAssertEqual(refresh.platforms.count, 2)
        let instagram = refresh.platforms[0]
        XCTAssertEqual(instagram.outcome, .success)
        XCTAssertEqual(instagram.fetched, 25)
        XCTAssertEqual(instagram.attempts, 1)
        XCTAssertEqual(instagram.httpStatus, 200)
        XCTAssertEqual(instagram.latencyMs, 412)
        XCTAssertNil(instagram.error)
        let mastodon = refresh.platforms[1]
        XCTAssertEqual(mastodon.outcome, .error)
        XCTAssertEqual(mastodon.error?.code, "auth_expired")

        let diagnostics = try decode(Diagnostics.self, "Diagnostics")
        XCTAssertEqual(diagnostics.db.totalPosts, 312)
        XCTAssertEqual(diagnostics.db.postsByPlatform["mastodon"], 271)
        XCTAssertEqual(diagnostics.db.journalMode, "wal")
        XCTAssertTrue(diagnostics.db.foreignKeys)
        XCTAssertEqual(diagnostics.platforms.count, 2)
        let runs = diagnostics.platforms[0].recentRuns
        XCTAssertEqual(runs.count, 2)
        XCTAssertEqual(runs[0].endpoint, "GET graph.instagram.com/v27.0/me/media")
        XCTAssertNil(runs[1].httpStatus)
        XCTAssertNil(runs[1].responseBytes)
        XCTAssertEqual(runs[1].attempts, 2)
        XCTAssertEqual(runs[1].error?.code, "timeout")
        let mastodonDiag = diagnostics.platforms[1]
        XCTAssertFalse(mastodonDiag.connected)
        XCTAssertNil(mastodonDiag.status)
        XCTAssertNil(mastodonDiag.lastSyncedAt)
        XCTAssertTrue(mastodonDiag.recentRuns.isEmpty)
    }

    func testDecodesRemainingExamples() throws {
        let pair = try decode(PairResponse.self, "PairResponse")
        XCTAssertEqual(pair.sessionToken, "example-session-token-0001")
        XCTAssertEqual(pair.expiresAt, utcDate(2026, 12, 31, 10))

        let authors = try decode(AuthorsResponse.self, "AuthorsResponse").authors
        XCTAssertEqual(authors.map(\.authorId), ["109000000000000001", "17840000000000001"])
        XCTAssertEqual(authors[0].postCount, 12)
        XCTAssertNil(authors[1].avatarUrl)

        let health = try decode(HealthResponse.self, "Health")
        XCTAssertEqual(health.status, "ok")

        let error = try decode(ErrorEnvelope.self, "Error")
        XCTAssertEqual(error.error.code, "unauthenticated")
        XCTAssertNil(error.error.retryAfterS)

        let cooldown = try decode(ErrorEnvelope.self, "RefreshCooldownError")
        XCTAssertEqual(cooldown.error.code, "refresh_cooldown")
        XCTAssertEqual(cooldown.error.retryAfterS, 12)
    }

    func testRequestBodiesMatchExamples() throws {
        try assertEncodes(PairRequest(code: "7KQ4-MZ2D", deviceName: "Ali's iPhone"), as: "PairRequest")
        try assertEncodes(ConnectCompleteRequest(handoff: "example-handoff-code-0001"), as: "ConnectCompleteRequest")
    }

    private func assertEncodes<T: Encodable>(_ value: T, as fixture: String,
                                             file: StaticString = #filePath, line: UInt = #line) throws {
        let encoded = try JSONSerialization.jsonObject(with: JSONCoding.encoder.encode(value)) as? NSDictionary
        let expected = try JSONSerialization.jsonObject(with: Fixture.data(fixture)) as? NSDictionary
        XCTAssertEqual(encoded, expected, file: file, line: line)
    }
}
