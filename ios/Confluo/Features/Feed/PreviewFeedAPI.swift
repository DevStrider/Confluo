// Debug-only: a FeedAPI that serves the sample posts, for SwiftUI previews and the screenshot mode.
#if DEBUG
import Foundation

struct PreviewFeedAPI: FeedAPI {
    func feed(_ query: FeedQuery, cursor: String?) async throws -> FeedPage {
        FeedPage(posts: PreviewPosts.all, nextCursor: nil)
    }

    func refresh() async throws -> RefreshResult {
        throw APIError.cooldown(retryAfter: 30)
    }

    func accounts() async throws -> [Account] { [] }

    func authors() async throws -> [Author] {
        let unique = Dictionary(PreviewPosts.all.map { ($0.author.id, $0) }, uniquingKeysWith: { first, _ in first })
        return unique.values.map { post in
            Author(platform: post.platform, authorId: post.author.id, handle: post.author.handle,
                   name: post.author.name, avatarUrl: nil, postCount: 1)
        }
    }
}

extension FeedModel {
    /// One shared model for the `-ConfluoPreviewFeed` screenshot mode.
    static let preview = FeedModel(api: PreviewFeedAPI(), onUnauthorized: {})
}
#endif
