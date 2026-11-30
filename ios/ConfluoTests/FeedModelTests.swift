// Checks the feed's refresh, paging, banners and the stale-response guard, using FakeFeedAPI.
import XCTest
@testable import Confluo

private func post(_ id: String, _ platform: Platform = .mastodon) -> Post {
    Post(id: id, platform: platform, platformPostId: "platform-\(id)",
         author: PostAuthor(id: "author-1", handle: "@user_1@mastodon.social", name: "User 1", avatarUrl: nil),
         text: "Post \(id)", contentWarning: nil, sensitive: false, boostedBy: nil,
         permalink: URL(string: "https://example.invalid/\(id)")!, createdAt: utcDate(2026, 12, 2),
         editedAt: nil, media: [])
}

private func page(_ ids: [String], next: String? = nil, platform: Platform = .mastodon) -> FeedPage {
    FeedPage(posts: ids.map { post($0, platform) }, nextCursor: next)
}

private func outcome(_ platform: Platform, error: PlatformError? = nil) -> PlatformRefresh {
    PlatformRefresh(platform: platform, outcome: error == nil ? .success : .error,
                    fetched: 0, inserted: 0, updated: 0, skipped: 0, attempts: 1,
                    httpStatus: nil, latencyMs: nil, responseBytes: nil, error: error)
}

private func refreshResult(_ platforms: [PlatformRefresh]) -> RefreshResult {
    RefreshResult(startedAt: utcDate(2026, 12, 3), finishedAt: utcDate(2026, 12, 3), platforms: platforms)
}

/// Filters that only show Mastodon posts (a different query from the default "everything").
private var mastodonOnly: FiltersState {
    var filters = FiltersState()
    filters.setPlatform(.instagram, included: false)
    return filters
}

@MainActor
final class FeedModelTests: XCTestCase {
    // XCTest creates a new instance for every test, so each test gets a fresh fake.
    private let api = FakeFeedAPI()
    private var unauthorizedCalls = 0

    override func tearDown() async throws {
        await api.releaseAll()
        try await super.tearDown()
    }

    private func makeModel() -> FeedModel {
        FeedModel(api: api, onUnauthorized: { [weak self] in self?.unauthorizedCalls += 1 })
    }

    private func ids(_ model: FeedModel) -> [String] { model.posts.map(\.id) }

    // MARK: Refresh and reload

    func testRefreshThenReloadFromFirstPage() async {
        await api.script(feed: [.success(page(["1", "2"], next: "c2")), .success(page(["9", "1"], next: "c9"))],
                         refresh: [.success(refreshResult([outcome(.instagram), outcome(.mastodon)]))])
        let model = makeModel()
        await model.reload()

        await model.refresh()

        let requests = await api.feedRequests
        let refreshCount = await api.refreshCount
        XCTAssertEqual(refreshCount, 1)
        XCTAssertEqual(requests.map(\.cursor), [nil, nil], "after a refresh the feed starts again at page 1")
        XCTAssertEqual(ids(model), ["9", "1"])
        XCTAssertNil(model.banner)
        XCTAssertFalse(model.isLoading)
    }

    func testCooldownShowsUpToDateNotError() async {
        await api.script(feed: [.success(page(["1"]))], refresh: [.failure(.cooldown(retryAfter: 12))])
        let model = makeModel()

        await model.refresh()

        XCTAssertEqual(model.banner, .upToDate)
        XCTAssertEqual(ids(model), ["1"], "the stored posts still load")
        XCTAssertEqual(unauthorizedCalls, 0)
    }

    func testPlatformErrorBannerKeepsOtherPlatformPosts() async {
        let expired = PlatformError(code: "auth_expired", message: "Mastodon login expired. Reconnect the account.")
        await api.script(feed: [.success(page(["1", "2"], platform: .instagram))],
                         refresh: [.success(refreshResult([outcome(.instagram), outcome(.mastodon, error: expired)]))])
        let model = makeModel()

        await model.refresh()

        XCTAssertEqual(model.banner, .platformErrors([PlatformProblem(platform: .mastodon, message: expired.message)]))
        XCTAssertEqual(ids(model), ["1", "2"])
    }

    func testAccountChangedIsSilent() async {
        let changed = PlatformError(code: "account_changed", message: "Account changed during refresh.")
        await api.script(feed: [.success(page(["1"]))],
                         refresh: [.success(refreshResult([outcome(.instagram, error: changed), outcome(.mastodon)]))])
        let model = makeModel()

        await model.refresh()

        XCTAssertNil(model.banner)
    }

    func testOfflineKeepsExistingPosts() async {
        await api.script(feed: [.success(page(["1", "2"])), .failure(.offline)],
                         refresh: [.failure(.unreachable)])
        let model = makeModel()
        await model.reload()

        await model.refresh()
        XCTAssertEqual(model.banner, .offline)
        XCTAssertEqual(ids(model), ["1", "2"])

        await model.reload()
        XCTAssertEqual(model.banner, .offline)
        XCTAssertEqual(ids(model), ["1", "2"])
    }

    func testSuccessfulReloadClearsOfflineBanner() async {
        await api.script(feed: [.failure(.timeout), .success(page(["1"]))])
        let model = makeModel()
        await model.reload()
        XCTAssertEqual(model.banner, .offline)

        await model.reload()

        XCTAssertNil(model.banner)
        XCTAssertEqual(ids(model), ["1"])
    }

    func testUnauthorizedGoesToSession() async {
        await api.script(feed: [.failure(.unauthorized)])
        let model = makeModel()

        await model.reload()

        XCTAssertEqual(unauthorizedCalls, 1)
        XCTAssertNil(model.banner)
    }

    // MARK: Paging

    func testLoadMoreAppendsAndStopsAtNilCursor() async {
        await api.script(feed: [.success(page(["1", "2"], next: "c2")), .success(page(["3", "4"], next: nil))])
        let model = makeModel()
        await model.reload()

        await model.loadMoreIfNeeded(current: model.posts[1])
        XCTAssertEqual(ids(model), ["1", "2", "3", "4"])

        await model.loadMoreIfNeeded(current: model.posts[3])  // no next_cursor: nothing is requested
        let requests = await api.feedRequests
        XCTAssertEqual(requests.map(\.cursor), [nil, "c2"])
    }

    func testLoadMoreDeduplicatesByID() async {
        await api.script(feed: [.success(page(["1", "2"], next: "c2")), .success(page(["2", "3"], next: nil))])
        let model = makeModel()
        await model.reload()

        await model.loadMoreIfNeeded(current: model.posts[1])

        XCTAssertEqual(ids(model), ["1", "2", "3"])
    }

    func testFilterChangeResetsCursor() async {
        await api.script(feed: [.success(page(["1", "2"], next: "c2")), .success(page(["7"], next: nil))])
        let model = makeModel()
        await model.reload()

        await model.apply(mastodonOnly)

        let requests = await api.feedRequests
        XCTAssertEqual(requests.last?.cursor, nil)
        XCTAssertEqual(requests.last?.query.platforms, [.mastodon])
        XCTAssertEqual(ids(model), ["7"])
        XCTAssertEqual(model.filters, mastodonOnly)
    }

    // MARK: Stale responses (the test releases answers in any order)

    func testFilterChangeDuringNextPageDiscardsOldPage() async {
        let model = makeModel()
        let first = Task { await model.reload() }
        await api.waitForFeedRequests(1)
        await api.releaseFeed(0, with: .success(page(["a1", "a2"], next: "a-c2")))
        await first.value

        let more = Task { await model.loadMoreIfNeeded(current: model.posts[1]) }  // request 1: page 2 of A
        await api.waitForFeedRequests(2)
        let switched = Task { await model.apply(mastodonOnly) }                    // request 2: page 1 of B
        await api.waitForFeedRequests(3)

        await api.releaseFeed(1, with: .success(page(["a3", "a4"], next: "a-c4")))  // A's page 2 arrives late
        await more.value
        XCTAssertEqual(ids(model), ["a1", "a2"], "A's page 2 must not be appended after switching to B")

        await api.releaseFeed(2, with: .success(page(["b1"], next: nil)))
        await switched.value
        XCTAssertEqual(ids(model), ["b1"])
        XCTAssertFalse(model.isLoadingMore)
    }

    func testOutOfOrderFilterResponsesKeepNewest() async throws {
        let model = makeModel()
        let loadA = Task { await model.apply(FiltersState()) }
        await api.waitForFeedRequests(1)
        let loadB = Task { await model.apply(mastodonOnly) }
        await api.waitForFeedRequests(2)

        await api.releaseFeed(1, with: .success(page(["b1", "b2"], next: "b-c2")))
        await loadB.value
        await api.releaseFeed(0, with: .success(page(["a1"], next: "a-c1")))
        await loadA.value

        XCTAssertEqual(ids(model), ["b1", "b2"])
        XCTAssertEqual(model.filters, mastodonOnly)
        // The cursor is B's too: the next page continues B's list.
        await api.script(feed: [.success(page(["b3"]))])
        await model.loadMoreIfNeeded(current: try XCTUnwrap(model.posts.last))
        let requests = await api.feedRequests
        XCTAssertEqual(requests.last?.cursor, "b-c2")
    }

    func testRefreshDuringFilterChangeShowsNewFilter() async {
        let model = makeModel()
        let refreshing = Task { await model.refresh() }
        await api.waitForRefreshes(1)
        await api.releaseRefresh(0, with: .success(refreshResult([outcome(.mastodon)])))
        await api.waitForFeedRequests(1)  // the refresh's reload, still for the old filters

        let switched = Task { await model.apply(mastodonOnly) }
        await api.waitForFeedRequests(2)
        await api.releaseFeed(1, with: .success(page(["b1"])))
        await switched.value

        await api.releaseFeed(0, with: .success(page(["a1", "a2"])))  // the old reload arrives late
        await refreshing.value

        XCTAssertEqual(ids(model), ["b1"])
        XCTAssertFalse(model.isLoading)
    }

    func testConcurrentLoadMoreRequestsOnlyOneInFlight() async {
        await api.script(feed: [.success(page(["1", "2"], next: "c2"))])
        let model = makeModel()
        await model.reload()

        let firstScroll = Task { await model.loadMoreIfNeeded(current: model.posts[1]) }
        let secondScroll = Task { await model.loadMoreIfNeeded(current: model.posts[1]) }
        await api.waitForFeedRequests(2)
        for _ in 0..<100 { await Task.yield() }  // give a second request every chance to start

        let requests = await api.feedRequests
        XCTAssertEqual(requests.map(\.cursor), [nil, "c2"], "only one next-page request may be in flight")
        XCTAssertTrue(model.isLoadingMore)

        await api.releaseFeed(1, with: .success(page(["3"], next: nil)))
        await firstScroll.value
        await secondScroll.value
        XCTAssertEqual(ids(model), ["1", "2", "3"])
        XCTAssertFalse(model.isLoadingMore)
    }

    // MARK: Filter options

    func testLoadFilterOptionsFetchesAccountsAndAuthors() async {
        let account = Account(platform: .instagram, handle: "confluo_demo", displayName: "Confluo", avatarUrl: nil,
                              status: .ok, lastSyncedAt: nil, tokenExpiresAt: nil)
        let author = Author(platform: .mastodon, authorId: "1", handle: "@user_1@mastodon.social", name: "User 1",
                            avatarUrl: nil, postCount: 3)
        await api.set(accounts: .success([account]), authors: .success([author]))
        let model = makeModel()

        await model.loadFilterOptions()

        XCTAssertEqual(model.accounts, [account])
        XCTAssertEqual(model.authors, [author])
    }
}
