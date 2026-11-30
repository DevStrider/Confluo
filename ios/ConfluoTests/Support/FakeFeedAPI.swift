// A fake backend for FeedModel: answers from a script, or holds each request until the test releases it.
import Foundation
@testable import Confluo

actor FakeFeedAPI: FeedAPI {
    struct FeedRequest: Equatable {
        let query: FeedQuery
        let cursor: String?
    }

    /// Answers used in order. When a list is empty, the request waits for `releaseFeed`/`releaseRefresh`.
    private var scriptedFeed: [Result<FeedPage, APIError>] = []
    private var scriptedRefresh: [Result<RefreshResult, APIError>] = []
    var accountsResult: Result<[Account], APIError> = .success([])
    var authorsResult: Result<[Author], APIError> = .success([])

    /// Every feed request in the order the model made it (index = the number to release).
    private(set) var feedRequests: [FeedRequest] = []
    private(set) var refreshCount = 0
    private var heldFeeds: [Int: CheckedContinuation<FeedPage, any Error>] = [:]
    private var heldRefreshes: [Int: CheckedContinuation<RefreshResult, any Error>] = [:]

    func script(feed: [Result<FeedPage, APIError>] = [], refresh: [Result<RefreshResult, APIError>] = []) {
        scriptedFeed += feed
        scriptedRefresh += refresh
    }

    func set(accounts: Result<[Account], APIError>, authors: Result<[Author], APIError>) {
        accountsResult = accounts
        authorsResult = authors
    }

    // MARK: FeedAPI

    func feed(_ query: FeedQuery, cursor: String?) async throws -> FeedPage {
        if !scriptedFeed.isEmpty {
            feedRequests.append(FeedRequest(query: query, cursor: cursor))
            return try scriptedFeed.removeFirst().get()
        }
        return try await withCheckedThrowingContinuation { continuation in
            heldFeeds[feedRequests.count] = continuation
            feedRequests.append(FeedRequest(query: query, cursor: cursor))
        }
    }

    func refresh() async throws -> RefreshResult {
        if !scriptedRefresh.isEmpty {
            refreshCount += 1
            return try scriptedRefresh.removeFirst().get()
        }
        return try await withCheckedThrowingContinuation { continuation in
            heldRefreshes[refreshCount] = continuation
            refreshCount += 1
        }
    }

    func accounts() async throws -> [Account] { try accountsResult.get() }
    func authors() async throws -> [Author] { try authorsResult.get() }

    // MARK: Test controls

    /// Lets held feed request number `index` finish with `result`.
    func releaseFeed(_ index: Int, with result: Result<FeedPage, APIError>) {
        heldFeeds.removeValue(forKey: index)?.resume(with: result)
    }

    func releaseRefresh(_ index: Int, with result: Result<RefreshResult, APIError>) {
        heldRefreshes.removeValue(forKey: index)?.resume(with: result)
    }

    var heldFeedCount: Int { heldFeeds.count }

    /// Waits (by yielding, at most ~10 000 times) until the model has made `count` feed requests.
    func waitForFeedRequests(_ count: Int) async {
        var tries = 0
        while feedRequests.count < count && tries < 10_000 {
            tries += 1
            await Task.yield()
        }
    }

    func waitForRefreshes(_ count: Int) async {
        var tries = 0
        while refreshCount < count && tries < 10_000 {
            tries += 1
            await Task.yield()
        }
    }

    /// Fails every request still held, so no test task waits forever.
    func releaseAll() {
        for continuation in heldFeeds.values { continuation.resume(throwing: CancellationError()) }
        for continuation in heldRefreshes.values { continuation.resume(throwing: CancellationError()) }
        heldFeeds = [:]
        heldRefreshes = [:]
    }
}
