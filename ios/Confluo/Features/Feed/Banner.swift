// The message shown above the feed: offline, refresh errors per platform, "Up to date", or another error.
import Foundation

/// A platform whose refresh failed, with the server's message (safe to show).
struct PlatformProblem: Hashable, Sendable {
    let platform: Platform
    let message: String
}

enum Banner: Hashable, Sendable {
    /// No internet, or the backend is unreachable or timed out. The posts already shown stay.
    case offline
    /// Some platforms failed to refresh. The other platforms' posts are still stored and shown.
    case platformErrors([PlatformProblem])
    /// A refresh within the 30 s cooldown: the stored posts are already current.
    case upToDate
    /// Any other error, e.g. an answer the app could not read.
    case failed(String)

    /// The banner for a refresh result: the platforms that failed, or nil if none did.
    /// `account_changed` is left out: the account was replaced during the refresh, which is not an error.
    static func from(_ result: RefreshResult) -> Banner? {
        let problems = result.platforms.compactMap { outcome -> PlatformProblem? in
            guard outcome.outcome == .error, let error = outcome.error,
                  error.code != "account_changed" else { return nil }
            return PlatformProblem(platform: outcome.platform, message: error.message)
        }
        return problems.isEmpty ? nil : .platformErrors(problems)
    }

    /// Offline and load errors go away once a load succeeds; refresh results stay until dismissed.
    var clearsOnSuccessfulLoad: Bool {
        switch self {
        case .offline, .failed: true
        case .platformErrors, .upToDate: false
        }
    }
}
