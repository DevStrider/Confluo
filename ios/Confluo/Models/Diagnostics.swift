// Server-side measurements from GET /api/diagnostics (API.md "Diagnostics").
import Foundation

struct Diagnostics: Codable, Equatable, Sendable {
    let serverTime: Date
    let db: DatabaseInfo
    let platforms: [PlatformDiagnostics]
}

struct DatabaseInfo: Codable, Equatable, Sendable {
    let totalPosts: Int
    /// Keyed by platform name ("instagram", "mastodon").
    let postsByPlatform: [String: Int]
    let journalMode: String
    let foreignKeys: Bool
}

struct PlatformDiagnostics: Codable, Equatable, Sendable {
    let platform: Platform
    let connected: Bool
    /// nil when the platform is not connected.
    let status: AccountStatus?
    let lastSyncedAt: Date?
    /// The last 5 runs, newest first.
    let recentRuns: [RefreshRun]
}

/// One recorded upstream fetch. Any measured value can be nil ("not measured").
struct RefreshRun: Codable, Equatable, Sendable {
    let startedAt: Date
    let endpoint: String
    let outcome: RefreshOutcome
    let attempts: Int
    let httpStatus: Int?
    let latencyMs: Int?
    let responseBytes: Int?
    let fetched: Int
    let inserted: Int
    let updated: Int
    let skipped: Int
    let error: PlatformError?
}
