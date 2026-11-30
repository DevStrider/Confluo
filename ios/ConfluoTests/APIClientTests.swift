// Checks APIClient requests, error mapping, token handling, timeouts and metrics against a stubbed URLSession.
import XCTest
@testable import Confluo

@MainActor
final class APIClientTests: XCTestCase {
    private let baseURL = URL(string: "https://backend.example.invalid")!
    private var store = KeychainStore(service: "edu.guc.netw903.confluo.tests.\(UUID().uuidString)")
    private var metrics = NetworkMetricsStore()

    override func tearDown() async throws {
        store.delete()
        try await super.tearDown()
    }

    private func makeClient(token: String? = "test-session-token") throws -> APIClient {
        if let token { try store.save(token) }
        return APIClient(baseURL: baseURL, session: StubURLProtocol.session(), tokenStore: store, metrics: metrics)
    }

    /// Runs `body` and returns the APIError it threw, failing the test otherwise.
    private func apiError(_ body: () async throws -> Void,
                          file: StaticString = #filePath, line: UInt = #line) async -> APIError? {
        do {
            try await body()
            XCTFail("Expected an APIError", file: file, line: line)
        } catch let error as APIError {
            return error
        } catch {
            XCTFail("Expected an APIError, got \(error)", file: file, line: line)
        }
        return nil
    }

    // MARK: Error mapping

    func test401MapsToUnauthorizedAndClearsToken() async throws {
        let client = try makeClient()
        let body = try Fixture.data("Error")
        StubURLProtocol.reset { StubURLProtocol.json(401, body, for: $0) }

        let error = await apiError { _ = try await client.accounts() }

        XCTAssertEqual(error, .unauthorized)
        XCTAssertNil(store.load(), "A real 401 must delete the session token")
    }

    func testUnreachableDoesNotClearSession() async throws {
        let client = try makeClient()
        for code in [URLError.Code.cannotConnectToHost, .cannotFindHost, .networkConnectionLost] {
            StubURLProtocol.reset { _ in throw URLError(code) }

            let error = await apiError { _ = try await client.accounts() }

            XCTAssertEqual(error, .unreachable, "\(code)")
            XCTAssertEqual(store.load(), "test-session-token", "An unreachable backend must keep the session")
        }
    }

    func testOfflineMapping() async throws {
        let client = try makeClient()
        StubURLProtocol.reset { _ in throw URLError(.notConnectedToInternet) }
        let error = await apiError { _ = try await client.accounts() }
        XCTAssertEqual(error, .offline)
        XCTAssertNotNil(store.load())
    }

    func testTimeoutMapping() async throws {
        let client = try makeClient()
        StubURLProtocol.reset { _ in throw URLError(.timedOut) }
        let error = await apiError { _ = try await client.accounts() }
        XCTAssertEqual(error, .timeout)
        XCTAssertNotNil(store.load())
    }

    func test429CooldownMapping() async throws {
        let client = try makeClient()
        let body = try Fixture.data("RefreshCooldownError")
        StubURLProtocol.reset { StubURLProtocol.json(429, body, for: $0) }

        let error = await apiError { _ = try await client.refresh() }

        XCTAssertEqual(error, .cooldown(retryAfter: 12))
    }

    func testServerErrorMapping() async throws {
        let client = try makeClient()
        StubURLProtocol.reset { StubURLProtocol.json(400, Data(#"{"error":{"code":"x","message":"y"}}"#.utf8), for: $0) }

        let error = await apiError { _ = try await client.accounts() }

        XCTAssertEqual(error, .server(code: "x", message: "y"))
    }

    func testServerErrorWithoutBodyStillMaps() async throws {
        let client = try makeClient()
        StubURLProtocol.reset { StubURLProtocol.json(502, Data("<html>Bad gateway</html>".utf8), for: $0) }

        let error = await apiError { _ = try await client.accounts() }

        XCTAssertEqual(error, .server(code: "http_502", message: "The server returned an error (HTTP 502)."))
    }

    func testBadJSONMapsToDecoding() async throws {
        let client = try makeClient()
        StubURLProtocol.reset { StubURLProtocol.json(200, Data("not json".utf8), for: $0) }

        let error = await apiError { _ = try await client.accounts() }

        XCTAssertEqual(error, .decoding)
    }

    // MARK: Requests

    func testBearerHeaderSentAndNeverInURL() async throws {
        let client = try makeClient(token: "secret-token-123")
        let body = try Fixture.data("FeedPage")
        StubURLProtocol.reset { StubURLProtocol.json(200, body, for: $0) }

        _ = try await client.feed(FeedQuery(platforms: [.mastodon]), cursor: "abc")

        let request = try XCTUnwrap(StubURLProtocol.requests.first)
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer secret-token-123")
        let url = try XCTUnwrap(request.url?.absoluteString)
        XCTAssertFalse(url.contains("secret-token-123"))
        XCTAssertTrue(url.hasPrefix("https://backend.example.invalid/api/feed?"))
        XCTAssertTrue(url.contains("platforms=mastodon"))
        XCTAssertTrue(url.contains("cursor=abc"))
    }

    func testPairSendsNoBearerAndReturnsSession() async throws {
        let client = try makeClient(token: nil)
        let body = try Fixture.data("PairResponse")
        StubURLProtocol.reset { StubURLProtocol.json(201, body, for: $0) }

        let response = try await client.pair(code: "7KQ4-MZ2D", deviceName: "Ali's iPhone")

        XCTAssertEqual(response.sessionToken, "example-session-token-0001")
        let request = try XCTUnwrap(StubURLProtocol.requests.first)
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.url?.path(), "/api/pair")
        XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"))
        XCTAssertEqual(request.value(forHTTPHeaderField: "Content-Type"), "application/json")
    }

    func testAuthenticatedCallWithoutTokenIsUnauthorizedAndSendsNothing() async throws {
        let client = try makeClient(token: nil)
        StubURLProtocol.reset { StubURLProtocol.json(200, Data(), for: $0) }

        let error = await apiError { _ = try await client.accounts() }

        XCTAssertEqual(error, .unauthorized)
        XCTAssertTrue(StubURLProtocol.requests.isEmpty)
    }

    func testRequestsUseContractMethodsAndPaths() async throws {
        let client = try makeClient()
        let start = try Fixture.data("ConnectStartResponse")
        let complete = try Fixture.data("ConnectCompleteResponse")
        StubURLProtocol.reset { request in
            switch request.url?.path() {
            case "/api/connect/mastodon/start": StubURLProtocol.json(200, start, for: request)
            case "/api/connect/complete": StubURLProtocol.json(200, complete, for: request)
            default: StubURLProtocol.json(204, Data(), for: request)
            }
        }

        _ = try await client.startConnect(.mastodon)
        _ = try await client.completeConnect(handoff: "h")
        try await client.disconnect(.instagram)
        try await client.logout()

        let calls = StubURLProtocol.requests.map { "\($0.httpMethod ?? "?") \($0.url?.path() ?? "?")" }
        XCTAssertEqual(calls, [
            "POST /api/connect/mastodon/start",
            "POST /api/connect/complete",
            "DELETE /api/accounts/instagram",
            "POST /api/session/logout",
        ])
    }

    func testRefreshUsesSixtySecondTimeoutOthersFifteen() async throws {
        let client = try makeClient()
        let refresh = try Fixture.data("RefreshResult")
        let accounts = try Fixture.data("AccountsResponse")
        StubURLProtocol.reset { request in
            StubURLProtocol.json(200, request.url?.path() == "/api/refresh" ? refresh : accounts, for: request)
        }

        _ = try await client.refresh()
        _ = try await client.accounts()

        XCTAssertEqual(StubURLProtocol.requests.map(\.timeoutInterval), [60, 15])
        XCTAssertEqual(APIClient.timeout(for: .refresh), 60)
        XCTAssertEqual(APIClient.timeout(for: .feed), 15)
        XCTAssertEqual(APIClient.timeout(for: .pair), 15)
    }

    // MARK: Metrics

    func testMetricsRecordedWithoutQuery() async throws {
        let client = try makeClient()
        let body = try Fixture.data("FeedPage")
        StubURLProtocol.reset { StubURLProtocol.json(200, body, for: $0) }

        _ = try await client.feed(FeedQuery(platforms: [.instagram]), cursor: nil)

        let metric = try XCTUnwrap(metrics.recent.first)
        XCTAssertEqual(metric.method, "GET")
        XCTAssertEqual(metric.path, "/api/feed")
        XCTAssertEqual(metric.status, 200)
        XCTAssertNil(metric.error)
        // The per-task delegate delivered URLSessionTaskMetrics before the response was handled.
        XCTAssertEqual(metric.transactionCount, 1)
    }

    func testFailedRequestIsRecordedWithError() async throws {
        let client = try makeClient()
        StubURLProtocol.reset { _ in throw URLError(.cannotConnectToHost) }

        _ = await apiError { _ = try await client.accounts() }

        let metric = try XCTUnwrap(metrics.recent.first)
        XCTAssertEqual(metric.path, "/api/accounts")
        XCTAssertNil(metric.status)
        XCTAssertNotNil(metric.error)
    }

    func testMetricsStoreKeepsNewestTwenty() {
        for index in 0..<25 {
            metrics.record(RequestMetric.make(method: "GET", path: "/api/\(index)", status: 200, error: nil, metrics: nil))
        }
        XCTAssertEqual(metrics.recent.count, 20)
        XCTAssertEqual(metrics.recent.first?.path, "/api/24")
        XCTAssertEqual(metrics.recent.last?.path, "/api/5")
    }
}
