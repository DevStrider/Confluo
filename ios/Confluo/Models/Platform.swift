// The two social platforms Confluo aggregates; raw values match the API's "platform" strings.
import Foundation

enum Platform: String, Codable, CaseIterable, Sendable, Identifiable {
    case instagram
    case mastodon

    var id: String { rawValue }

    /// Human-readable name, e.g. for "Open in Instagram".
    var displayName: String {
        switch self {
        case .instagram: "Instagram"
        case .mastodon: "Mastodon"
        }
    }
}
