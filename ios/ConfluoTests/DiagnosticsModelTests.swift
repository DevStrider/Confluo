// Checks that the Diagnostics screen combines server and app measurements and survives errors.
import XCTest
@testable import Confluo

/// A fake backend for DiagnosticsModel.
private actor FakeDiagnosticsAPI: DiagnosticsAPI {
    var result: Result<Diagnostics, APIError>

    init(_ result: Result<Diagnostics, APIError>) { self.result = result }

    func set(_ result: Result<Diagnostics, APIError>) { self.result = result }

    func diagnostics() async throws -> Diagnostics { try result.get() }
}

@MainActor
final class DiagnosticsModelTests: XCTestCase {
    private func example() throws -> Diagnostics {
        try JSONCoding.decoder.decode(Diagnostics.self, from: Fixture.data("Diagnostics"))
    }

    private func metric(_ path: String, status: Int? = 200) -> RequestMetric {
        RequestMetric.make(method: "GET", path: path, status: status,
                           error: status == nil ? "The request timed out." : nil, metrics: nil)
    }

    func testLoadCombinesServerAndClientMetrics() async throws {
        let store = NetworkMetricsStore()
        store.record(metric("/api/feed"))
        store.record(metric("/api/accounts"))
        let model = DiagnosticsModel(api: FakeDiagnosticsAPI(.success(try example())), metrics: store,
                                     onUnauthorized: {})

        await model.load()

        XCTAssertEqual(model.server, try example())
        XCTAssertEqual(model.client, store.recent)
        XCTAssertEqual(model.client.map(\.path), ["/api/accounts", "/api/feed"])
        XCTAssertNil(model.bannerMessage)
    }

    func testUnreachableKeepsLastDataAndShowsBanner() async throws {
        let store = NetworkMetricsStore()
        let api = FakeDiagnosticsAPI(.success(try example()))
        let model = DiagnosticsModel(api: api, metrics: store, onUnauthorized: {})
        await model.load()

        await api.set(.failure(.unreachable))
        store.record(metric("/api/diagnostics", status: nil))
        await model.load()

        XCTAssertEqual(model.server, try example(), "The last server data stays on screen")
        XCTAssertEqual(model.bannerMessage, APIError.unreachable.userMessage)
        XCTAssertEqual(model.client.first?.path, "/api/diagnostics", "The failed request still gets a row")

        await api.set(.success(try example()))
        await model.load()
        XCTAssertNil(model.bannerMessage, "A successful reload clears the banner")
    }

    func testOfflineShowsBanner() async {
        let model = DiagnosticsModel(api: FakeDiagnosticsAPI(.failure(.offline)), metrics: NetworkMetricsStore(),
                                     onUnauthorized: {})

        await model.load()

        XCTAssertNil(model.server)
        XCTAssertEqual(model.bannerMessage, APIError.offline.userMessage)
    }

    func testUnauthorizedReachesSession() async {
        var unauthorizedCalls = 0
        let model = DiagnosticsModel(api: FakeDiagnosticsAPI(.failure(.unauthorized)), metrics: NetworkMetricsStore(),
                                     onUnauthorized: { unauthorizedCalls += 1 })

        await model.load()

        XCTAssertEqual(unauthorizedCalls, 1)
        XCTAssertNil(model.bannerMessage, "The session takes over; no banner")
    }
}
