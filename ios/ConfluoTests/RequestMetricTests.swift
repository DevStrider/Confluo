// Checks the pure function that turns URLSession metrics into a Diagnostics row.
import XCTest
@testable import Confluo

/// A fake transaction, so tests don't need real URLSessionTaskTransactionMetrics.
private struct FakeTransaction: TransactionSnapshot {
    var domainLookupStartDate: Date?
    var domainLookupEndDate: Date?
    var connectStartDate: Date?
    var connectEndDate: Date?
    var secureConnectionStartDate: Date?
    var secureConnectionEndDate: Date?
    var requestStartDate: Date?
    var responseStartDate: Date?
    var isReusedConnection = false
    var networkProtocolName: String?
    var countOfResponseBodyBytesReceived: Int64 = 0
}

private struct FakeMetrics: MetricsSnapshot {
    var transactions: [any TransactionSnapshot]
    var taskInterval: DateInterval
}

final class RequestMetricTests: XCTestCase {
    /// Seconds after a fixed reference; binary fractions keep the millisecond maths exact.
    private func at(_ seconds: Double) -> Date { Date(timeIntervalSinceReferenceDate: 1_000 + seconds) }

    private func fullTransaction(protocolName: String = "h2") -> FakeTransaction {
        FakeTransaction(
            domainLookupStartDate: at(0), domainLookupEndDate: at(0.125),
            connectStartDate: at(0.125), connectEndDate: at(0.375),
            secureConnectionStartDate: at(0.25), secureConnectionEndDate: at(0.375),
            requestStartDate: at(0.375), responseStartDate: at(0.875),
            networkProtocolName: protocolName, countOfResponseBodyBytesReceived: 2048
        )
    }

    func testMeasuredTimingsInMilliseconds() {
        let metrics = FakeMetrics(transactions: [fullTransaction()],
                                  taskInterval: DateInterval(start: at(0), duration: 1))
        let metric = RequestMetric.make(method: "GET", path: "/api/feed", status: 200, error: nil, metrics: metrics)

        XCTAssertEqual(metric.dns, .measured(125))
        XCTAssertEqual(metric.connect, .measured(250))
        XCTAssertEqual(metric.tls, .measured(125))
        XCTAssertEqual(metric.ttfbMs, 500)
        XCTAssertEqual(metric.totalMs, 1000)
        XCTAssertEqual(metric.bytes, 2048)
        XCTAssertEqual(metric.protocolName, "h2")
        XCTAssertEqual(metric.transactionCount, 1)
        XCTAssertFalse(metric.reusedConnection)
    }

    func testReusedConnectionShowsReused() {
        var reused = FakeTransaction(requestStartDate: at(0), responseStartDate: at(0.25))
        reused.isReusedConnection = true
        let metrics = FakeMetrics(transactions: [reused], taskInterval: DateInterval(start: at(0), duration: 0.5))
        let metric = RequestMetric.make(method: "GET", path: "/api/accounts", status: 200, error: nil, metrics: metrics)

        XCTAssertEqual(metric.dns, .reused)
        XCTAssertEqual(metric.connect, .reused)
        XCTAssertEqual(metric.tls, .reused)
        XCTAssertTrue(metric.reusedConnection)
        XCTAssertEqual(metric.ttfbMs, 250)
    }

    func testMissingDatesAreUnavailableNotZero() {
        let metrics = FakeMetrics(transactions: [FakeTransaction()],
                                  taskInterval: DateInterval(start: at(0), duration: 0.5))
        let metric = RequestMetric.make(method: "GET", path: "/api/accounts", status: 200, error: nil, metrics: metrics)

        XCTAssertEqual(metric.dns, .unavailable)
        XCTAssertEqual(metric.connect, .unavailable)
        XCTAssertEqual(metric.tls, .unavailable)
        XCTAssertNil(metric.ttfbMs)
    }

    func testUsesLastTransactionAndCountsThem() {
        var first = fullTransaction(protocolName: "http/1.1")
        first.countOfResponseBodyBytesReceived = 10
        var last = fullTransaction(protocolName: "h2")
        last.domainLookupEndDate = at(0.5)
        let metrics = FakeMetrics(transactions: [first, last], taskInterval: DateInterval(start: at(0), duration: 2))
        let metric = RequestMetric.make(method: "GET", path: "/api/feed", status: 200, error: nil, metrics: metrics)

        XCTAssertEqual(metric.transactionCount, 2)
        XCTAssertEqual(metric.protocolName, "h2")
        XCTAssertEqual(metric.dns, .measured(500))
        XCTAssertEqual(metric.bytes, 2048)
        XCTAssertEqual(metric.totalMs, 2000)
    }

    func testFailedRequestHasErrorAndNilStatus() {
        let metric = RequestMetric.make(method: "GET", path: "/api/feed?tz=UTC", status: nil,
                                        error: "Backend unreachable", metrics: nil)

        XCTAssertNil(metric.status)
        XCTAssertEqual(metric.error, "Backend unreachable")
        XCTAssertEqual(metric.path, "/api/feed")
        XCTAssertEqual(metric.transactionCount, 0)
        XCTAssertEqual(metric.dns, .unavailable)
        XCTAssertNil(metric.totalMs)
        XCTAssertNil(metric.bytes)
    }
}
