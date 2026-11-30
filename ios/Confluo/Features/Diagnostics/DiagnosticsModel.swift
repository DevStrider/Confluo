// State of the Diagnostics screen: server measurements plus the app's own request metrics.
import Foundation
import Observation

/// The backend call DiagnosticsModel needs (APIClient in the app, a fake in tests).
protocol DiagnosticsAPI: Sendable {
    func diagnostics() async throws -> Diagnostics
}

extension APIClient: DiagnosticsAPI {}

@MainActor
@Observable
final class DiagnosticsModel {
    /// Backend → platforms and database facts from GET /api/diagnostics. Kept when a reload fails.
    private(set) var server: Diagnostics?
    /// App → backend: the last 20 requests this app made, newest first.
    private(set) var client: [RequestMetric] = []
    /// Shown above the data when the last reload failed (offline, unreachable, ...).
    private(set) var bannerMessage: String?
    private(set) var isLoading = false

    private let api: any DiagnosticsAPI
    private let metrics: NetworkMetricsStore
    private let onUnauthorized: @MainActor () -> Void

    init(api: any DiagnosticsAPI, metrics: NetworkMetricsStore,
         onUnauthorized: @escaping @MainActor () -> Void) {
        self.api = api
        self.metrics = metrics
        self.onUnauthorized = onUnauthorized
    }

    /// Asks the server for its measurements, then re-reads the app's own metrics.
    func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            server = try await api.diagnostics()
            bannerMessage = nil
        } catch let error as APIError {
            if error == .unauthorized {
                onUnauthorized()
            } else {
                bannerMessage = error.userMessage
            }
        } catch is CancellationError {
            // The view went away (e.g. pull-to-refresh released): nothing to show.
        } catch {
            bannerMessage = "Something went wrong. Please try again."
        }
        // Read after the call, so this very request (and a failed one) appears in the list.
        client = metrics.recent
    }
}
