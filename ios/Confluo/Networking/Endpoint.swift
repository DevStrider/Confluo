// The backend routes the app calls, with their HTTP method, path and whether they need the session.
import Foundation

enum Endpoint: Equatable, Sendable {
    case pair
    case logout
    case accounts
    case connectStart(Platform)
    case connectComplete
    case disconnect(Platform)
    case refresh
    case feed
    case authors
    case diagnostics

    var method: String {
        switch self {
        case .accounts, .feed, .authors, .diagnostics: "GET"
        case .disconnect: "DELETE"
        case .pair, .logout, .connectStart, .connectComplete, .refresh: "POST"
        }
    }

    /// The path without any query string (also used for metrics).
    var path: String {
        switch self {
        case .pair: "/api/pair"
        case .logout: "/api/session/logout"
        case .accounts: "/api/accounts"
        case .connectStart(let platform): "/api/connect/\(platform.rawValue)/start"
        case .connectComplete: "/api/connect/complete"
        case .disconnect(let platform): "/api/accounts/\(platform.rawValue)"
        case .refresh: "/api/refresh"
        case .feed: "/api/feed"
        case .authors: "/api/authors"
        case .diagnostics: "/api/diagnostics"
        }
    }

    /// Everything except pairing needs `Authorization: Bearer <token>`.
    var requiresAuth: Bool { self != .pair }
}
