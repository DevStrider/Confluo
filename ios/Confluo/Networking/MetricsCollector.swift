// A per-request URLSession delegate that captures the task's URLSessionTaskMetrics.
import Foundation
import os

final class MetricsCollector: NSObject, URLSessionTaskDelegate, Sendable {
    // URLSession calls the delegate on its own queue, so the value is guarded by a lock.
    private let collected = OSAllocatedUnfairLock<URLSessionTaskMetrics?>(initialState: nil)

    /// The metrics iOS reported for the task, if any.
    var metrics: URLSessionTaskMetrics? { collected.withLock { $0 } }

    func urlSession(_ session: URLSession, task: URLSessionTask,
                    didFinishCollecting metrics: URLSessionTaskMetrics) {
        collected.withLock { $0 = metrics }
    }
}
