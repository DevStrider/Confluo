// The result of POST /api/refresh: one outcome per connected platform (API.md "RefreshResult").
import Foundation

struct RefreshResult: Codable, Equatable, Sendable {
    let startedAt: Date
    let finishedAt: Date
    let platforms: [PlatformRefresh]
}

struct PlatformRefresh: Codable, Equatable, Sendable {
    let platform: Platform
    let outcome: RefreshOutcome
    let fetched: Int
    let inserted: Int
    let updated: Int
    let skipped: Int
    let attempts: Int
    /// nil when no response arrived (timeout or network error).
    let httpStatus: Int?
    let latencyMs: Int?
    let responseBytes: Int?
    let error: PlatformError?
}

enum RefreshOutcome: String, Codable, Sendable {
    case success, partial, error, skipped
}

/// A platform-side problem, e.g. `auth_expired`. `message` is safe to show.
struct PlatformError: Codable, Equatable, Sendable {
    let code: String
    let message: String
}
