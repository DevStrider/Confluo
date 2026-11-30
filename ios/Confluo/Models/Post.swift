// A stored post as returned by GET /api/feed (API.md "Post" and "FeedPage").
import Foundation

struct Post: Codable, Equatable, Hashable, Identifiable, Sendable {
    let id: String
    let platform: Platform
    let platformPostId: String
    let author: PostAuthor
    let text: String
    let contentWarning: String?
    let sensitive: Bool
    let boostedBy: String?
    let permalink: URL
    let createdAt: Date
    let editedAt: Date?
    let media: [Media]
}

struct PostAuthor: Codable, Equatable, Hashable, Sendable {
    let id: String
    let handle: String
    let name: String
    let avatarUrl: URL?
}

/// One photo, video or gif attached to a post. `url == nil` means the file is unavailable.
struct Media: Codable, Equatable, Hashable, Sendable {
    let type: MediaType
    let url: URL?
    let previewUrl: URL?
    let altText: String?
}

enum MediaType: String, Codable, Sendable {
    case image
    case video
    /// A silent looping MP4 (Mastodon "gifv").
    case gif
}

/// One page of the feed; `nextCursor` is nil on the last page.
struct FeedPage: Codable, Equatable, Sendable {
    let posts: [Post]
    let nextCursor: String?
}
