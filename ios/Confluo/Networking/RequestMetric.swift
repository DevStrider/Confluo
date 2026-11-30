// One app→backend request as shown in Diagnostics, built from URLSession metrics by a pure function.
import Foundation

/// A timing phase: measured, skipped because the connection was reused, or not reported by iOS.
enum Timing: Equatable, Sendable {
    case measured(Double)
    case reused
    case unavailable
}

struct RequestMetric: Identifiable, Equatable, Sendable {
    let id = UUID()
    let method: String
    /// Path only, never the query string.
    let path: String
    /// nil when no HTTP response arrived.
    let status: Int?
    /// Set when the request failed without a response.
    let error: String?
    let totalMs: Double?
    let dns: Timing
    let connect: Timing
    let tls: Timing
    /// Time to first byte: request sent → first response byte.
    let ttfbMs: Double?
    let bytes: Int?
    /// e.g. "h2" or "http/1.1".
    let protocolName: String?
    let transactionCount: Int
    let reusedConnection: Bool

    /// Builds a metric from the **last** transaction (the one that produced the final response).
    /// Missing dates become `.unavailable` / nil, never 0.
    static func make(method: String, path: String, status: Int?, error: String?,
                     metrics: (any MetricsSnapshot)?) -> RequestMetric {
        let last = metrics?.transactions.last
        let reused = last?.isReusedConnection ?? false

        func phase(_ start: Date?, _ end: Date?) -> Timing {
            if reused { return .reused }
            guard let ms = milliseconds(start, end) else { return .unavailable }
            return .measured(ms)
        }

        return RequestMetric(
            method: method,
            path: String(path.prefix { $0 != "?" }),
            status: status,
            error: error,
            totalMs: metrics.map { $0.taskInterval.duration * 1000 },
            dns: phase(last?.domainLookupStartDate, last?.domainLookupEndDate),
            connect: phase(last?.connectStartDate, last?.connectEndDate),
            tls: phase(last?.secureConnectionStartDate, last?.secureConnectionEndDate),
            ttfbMs: milliseconds(last?.requestStartDate, last?.responseStartDate),
            bytes: status == nil ? nil : last.map { Int(clamping: $0.countOfResponseBodyBytesReceived) },
            protocolName: last?.networkProtocolName,
            transactionCount: metrics?.transactions.count ?? 0,
            reusedConnection: reused
        )
    }

    /// Milliseconds between two dates, or nil if either is missing.
    private static func milliseconds(_ start: Date?, _ end: Date?) -> Double? {
        guard let start, let end, end >= start else { return nil }
        return end.timeIntervalSince(start) * 1000
    }
}
