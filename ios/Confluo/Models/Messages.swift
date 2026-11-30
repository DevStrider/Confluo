// Small request and response bodies of the API that are not domain objects.
import Foundation

struct PairRequest: Codable, Equatable, Sendable {
    let code: String
    let deviceName: String
}

struct PairResponse: Codable, Equatable, Sendable {
    let sessionToken: String
    let expiresAt: Date
}

struct ConnectStartResponse: Codable, Equatable, Sendable {
    let authorizeUrl: URL
}

struct ConnectCompleteRequest: Codable, Equatable, Sendable {
    let handoff: String
}

/// POST /api/connect/complete: `replacedPrevious` means a different account was connected before.
struct ConnectResult: Codable, Equatable, Sendable {
    let account: Account
    let replacedPrevious: Bool
}

/// GET /health. The app does not call it; it is here so every API.md example has a model.
struct HealthResponse: Codable, Equatable, Sendable {
    let status: String
    let version: String
}
