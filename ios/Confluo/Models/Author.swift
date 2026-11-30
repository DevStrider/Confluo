// An author of stored posts, for the filter picker (GET /api/authors).
import Foundation

struct Author: Codable, Equatable, Hashable, Identifiable, Sendable {
    let platform: Platform
    let authorId: String
    let handle: String
    let name: String
    let avatarUrl: URL?
    let postCount: Int

    /// The `platform:author_id` form that GET /api/feed expects in `authors`.
    var id: String { "\(platform.rawValue):\(authorId)" }
}

struct AuthorsResponse: Codable, Equatable, Sendable {
    let authors: [Author]
}
