// State of the Feed tab: first page, refresh, infinite scroll, filters, banners, and the stale-response guard.
import Foundation
import Observation

/// The backend calls FeedModel needs (APIClient in the app, a fake in tests).
protocol FeedAPI: Sendable {
    func feed(_ query: FeedQuery, cursor: String?) async throws -> FeedPage
    func refresh() async throws -> RefreshResult
    func accounts() async throws -> [Account]
    func authors() async throws -> [Author]
}

extension APIClient: FeedAPI {}

@MainActor
@Observable
final class FeedModel {
    /// The posts on screen, newest first, each id at most once.
    private(set) var posts: [Post] = []
    private(set) var banner: Banner?
    /// True while page 1 (or refresh + page 1) is loading.
    private(set) var isLoading = false
    /// True while the next page is loading.
    private(set) var isLoadingMore = false
    /// True once a page 1 has arrived, so an empty list means "no posts", not "not loaded yet".
    private(set) var hasLoaded = false
    private(set) var filters = FiltersState()
    /// For the Filters sheet: the connected accounts (toggle labels) and the stored authors (author picker).
    private(set) var accounts: [Account] = []
    private(set) var authors: [Author] = []
    private(set) var filterOptionsError: String?

    /// The current filters as a GET /api/feed query, in the device's time zone.
    var query: FeedQuery { filters.toQuery(tz: .current, now: .now) }

    private let api: any FeedAPI
    private let onUnauthorized: @MainActor () -> Void

    // Stale-response guard (spec §11). Every load of page 1 starts a new generation and cancels the
    // previous load. An answer is applied only if its generation is still the current one.
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var loadTask: Task<Void, Never>?
    @ObservationIgnored private var pageTask: Task<Void, Never>?
    /// The query page 1 was loaded with, and the cursor for the page after the last one shown.
    @ObservationIgnored private var shownQuery: FeedQuery?
    @ObservationIgnored private var nextCursor: String?

    init(api: any FeedAPI, onUnauthorized: @escaping @MainActor () -> Void) {
        self.api = api
        self.onUnauthorized = onUnauthorized
    }

    // MARK: - Actions

    /// Loads page 1 for the current filters, replacing the list when it arrives.
    func reload() async {
        let current = startNewGeneration()
        let task = Task { await loadFirstPage(current) }
        loadTask = task
        await task.value
    }

    /// Pull to refresh: the backend fetches new posts (POST /api/refresh), then page 1 is reloaded.
    func refresh() async {
        let current = startNewGeneration()
        let task = Task { await refreshThenLoad(current) }
        loadTask = task
        await task.value
    }

    /// Switches to new filters and loads their page 1. The old cursor belongs to the old filters.
    func apply(_ newFilters: FiltersState) async {
        filters = newFilters
        await reload()
    }

    /// Infinite scroll: when one of the last few posts appears, loads the next page, one request at a time.
    func loadMoreIfNeeded(current post: Post) async {
        guard pageTask == nil, let cursor = nextCursor, let query = shownQuery,
              posts.suffix(5).contains(where: { $0.id == post.id }) else { return }
        let current = generation
        isLoadingMore = true
        let task = Task { await loadNextPage(query: query, cursor: cursor, generation: current) }
        pageTask = task
        await task.value
    }

    /// Loads the connected accounts and the stored authors for the Filters sheet.
    func loadFilterOptions() async {
        do {
            async let loadedAccounts = api.accounts()
            async let loadedAuthors = api.authors()
            (accounts, authors) = try await (loadedAccounts, loadedAuthors)
            filterOptionsError = nil
        } catch is CancellationError {
            return
        } catch APIError.unauthorized {
            onUnauthorized()
        } catch {
            filterOptionsError = (error as? APIError)?.userMessage ?? "Couldn't load the filter options."
        }
    }

    func dismissBanner() {
        banner = nil
    }

    // MARK: - Loading

    /// Starts a new generation: older answers will be ignored and their tasks are cancelled.
    private func startNewGeneration() -> Int {
        generation += 1
        loadTask?.cancel()
        pageTask?.cancel()
        pageTask = nil
        isLoadingMore = false
        nextCursor = nil
        return generation
    }

    private func isCurrent(_ loadGeneration: Int) -> Bool {
        loadGeneration == generation
    }

    private func loadFirstPage(_ loadGeneration: Int) async {
        guard isCurrent(loadGeneration) else { return }  // replaced before it even started
        let query = self.query
        isLoading = true
        defer { if isCurrent(loadGeneration) { isLoading = false } }
        do {
            let page = try await api.feed(query, cursor: nil)
            guard isCurrent(loadGeneration) else { return }  // newer filters were chosen meanwhile
            posts = page.posts
            shownQuery = query
            nextCursor = page.nextCursor
            hasLoaded = true
            if banner?.clearsOnSuccessfulLoad == true { banner = nil }
        } catch {
            guard isCurrent(loadGeneration) else { return }
            show(error)
        }
    }

    private func refreshThenLoad(_ loadGeneration: Int) async {
        guard isCurrent(loadGeneration) else { return }
        isLoading = true
        defer { if isCurrent(loadGeneration) { isLoading = false } }
        do {
            let result = try await api.refresh()
            guard isCurrent(loadGeneration) else { return }
            banner = Banner.from(result)
        } catch APIError.cooldown {
            // Refreshed less than 30 s ago: not an error. The stored posts are still loaded below.
            guard isCurrent(loadGeneration) else { return }
            banner = .upToDate
        } catch {
            guard isCurrent(loadGeneration) else { return }
            show(error)
            return  // The posts on screen stay; loading page 1 would fail the same way.
        }
        await loadFirstPage(loadGeneration)
    }

    private func loadNextPage(query: FeedQuery, cursor: String, generation loadGeneration: Int) async {
        defer {
            if isCurrent(loadGeneration) {
                pageTask = nil
                isLoadingMore = false
            }
        }
        do {
            let page = try await api.feed(query, cursor: cursor)
            guard isCurrent(loadGeneration) else { return }  // the list was reloaded meanwhile
            let shownIDs = Set(posts.map(\.id))
            posts += page.posts.filter { !shownIDs.contains($0.id) }
            nextCursor = page.nextCursor
        } catch {
            guard isCurrent(loadGeneration) else { return }
            show(error)
        }
    }

    /// Turns an error into a banner. Existing posts are never cleared; only a real 401 ends the session.
    private func show(_ error: any Error) {
        if error is CancellationError { return }
        guard let error = error as? APIError else {
            banner = .failed("Something went wrong. Please try again.")
            return
        }
        switch error {
        case .unauthorized:
            onUnauthorized()
        case .offline, .timeout, .unreachable:
            banner = .offline
        case .cooldown:
            banner = .upToDate
        case .server, .decoding:
            banner = .failed(error.userMessage)
        }
    }
}
