// Keeps the last 20 app→backend request metrics for the Diagnostics screen.
import Foundation
import Observation

@MainActor
@Observable
final class NetworkMetricsStore {
    static let capacity = 20

    /// Newest first.
    private(set) var recent: [RequestMetric] = []

    nonisolated init() {}

    func record(_ metric: RequestMetric) {
        recent.insert(metric, at: 0)
        if recent.count > Self.capacity {
            recent.removeLast(recent.count - Self.capacity)
        }
    }
}
