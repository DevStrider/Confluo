// A connected platform account as returned by GET /api/accounts (API.md "Account").
import Foundation

struct Account: Codable, Equatable, Identifiable, Sendable {
    let platform: Platform
    let handle: String
    let displayName: String
    let avatarUrl: URL?
    let status: AccountStatus
    let lastSyncedAt: Date?
    let tokenExpiresAt: Date?

    /// One account per platform, so the platform identifies it.
    var id: Platform { platform }
}

enum AccountStatus: String, Codable, Sendable {
    case ok
    case reauthRequired = "reauth_required"
}

struct AccountsResponse: Codable, Equatable, Sendable {
    let accounts: [Account]
}
