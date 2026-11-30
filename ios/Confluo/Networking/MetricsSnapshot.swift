// The parts of URLSessionTaskMetrics that RequestMetric reads, as protocols so tests can use fakes.
import Foundation

/// One HTTP transaction (a task has several after redirects or retries).
protocol TransactionSnapshot {
    var domainLookupStartDate: Date? { get }
    var domainLookupEndDate: Date? { get }
    var connectStartDate: Date? { get }
    var connectEndDate: Date? { get }
    var secureConnectionStartDate: Date? { get }
    var secureConnectionEndDate: Date? { get }
    var requestStartDate: Date? { get }
    var responseStartDate: Date? { get }
    var isReusedConnection: Bool { get }
    var networkProtocolName: String? { get }
    var countOfResponseBodyBytesReceived: Int64 { get }
}

/// All transactions of one task plus its total duration.
protocol MetricsSnapshot {
    var transactions: [any TransactionSnapshot] { get }
    var taskInterval: DateInterval { get }
}

// The real URLSession types already have these properties, so they conform as they are.
extension URLSessionTaskTransactionMetrics: TransactionSnapshot {}

extension URLSessionTaskMetrics: MetricsSnapshot {
    var transactions: [any TransactionSnapshot] { transactionMetrics }
}
