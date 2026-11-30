// Every way an API call can fail, as the app's UI understands it, and how failures map to it.
import Foundation

enum APIError: Error, Equatable {
    /// The phone has no internet connection.
    case offline
    /// The backend did not answer within the request timeout.
    case timeout
    /// The backend could not be reached (tunnel down, DNS failure, connection lost). The session is kept.
    case unreachable
    /// A real HTTP 401: the session is missing, expired or revoked. The token has been deleted.
    case unauthorized
    /// POST /api/refresh was called again within 30 s.
    case cooldown(retryAfter: Int)
    /// Any other error response from the backend; `message` is safe to show.
    case server(code: String, message: String)
    /// The response was not the JSON the app expected.
    case decoding

    /// Maps a transport failure (no HTTP response at all).
    static func from(_ error: URLError) -> APIError {
        switch error.code {
        case .notConnectedToInternet, .dataNotAllowed, .internationalRoamingOff:
            .offline
        case .timedOut:
            .timeout
        default:
            // cannotConnectToHost, cannotFindHost, networkConnectionLost, TLS failures, ...
            .unreachable
        }
    }

    /// Maps a non-2xx HTTP response using the API's `{ "error": { code, message } }` body.
    static func from(status: Int, body: Data) -> APIError {
        let detail = (try? JSONCoding.decoder.decode(ErrorEnvelope.self, from: body))?.error
        if status == 401 {
            return .unauthorized
        }
        if status == 429, let detail, detail.code == "refresh_cooldown" {
            return .cooldown(retryAfter: detail.retryAfterS ?? 30)
        }
        if let detail {
            return .server(code: detail.code, message: detail.message)
        }
        return .server(code: "http_\(status)", message: "The server returned an error (HTTP \(status)).")
    }

    /// A sentence the UI can show to the user.
    var userMessage: String {
        switch self {
        case .offline: "You're offline. Check your connection and try again."
        case .timeout: "The Confluo server took too long to answer. Try again."
        case .unreachable: "Can't reach the Confluo server right now. Try again later."
        case .unauthorized: "Please pair this device again."
        case .cooldown: "Already up to date."
        case .server(_, let message): message
        case .decoding: "Something went wrong reading the server's answer."
        }
    }
}

/// The API's error body: `{ "error": { "code", "message", "retry_after_s"? } }`.
struct ErrorEnvelope: Codable, Equatable, Sendable {
    struct Detail: Codable, Equatable, Sendable {
        let code: String
        let message: String
        let retryAfterS: Int?
    }

    let error: Detail
}
