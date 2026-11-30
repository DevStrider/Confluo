// Debug-only sample posts for SwiftUI previews, shaped like the API.md examples. Never compiled into release builds.
#if DEBUG
import Foundation

enum PreviewPosts {
    private static func url(_ path: String) -> URL? { URL(string: "https://media.example.invalid/\(path)") }

    private static func post(id: String, platform: Platform, handle: String, name: String, text: String,
                             contentWarning: String? = nil, sensitive: Bool = false, boostedBy: String? = nil,
                             minutesAgo: Double, media: [Media]) -> Post {
        Post(id: id, platform: platform, platformPostId: "preview-\(id)",
             author: PostAuthor(id: "author-\(id)", handle: handle, name: name, avatarUrl: nil),
             text: text, contentWarning: contentWarning, sensitive: sensitive, boostedBy: boostedBy,
             permalink: URL(string: "https://example.invalid/post/\(id)") ?? URL(fileURLWithPath: "/"),
             createdAt: Date.now.addingTimeInterval(-minutesAgo * 60), editedAt: nil, media: media)
    }

    static let all: [Post] = [
        post(id: "1", platform: .instagram, handle: "confluo_demo", name: "Confluo", text: "Sunset at the GUC",
             minutesAgo: 4, media: [
                 Media(type: .image, url: url("image/1.jpg"), previewUrl: nil, altText: "Sunset over the campus"),
                 Media(type: .video, url: nil, previewUrl: url("thumb/2.jpg"), altText: nil),
             ]),
        post(id: "2", platform: .mastodon, handle: "@user_1@mastodon.social", name: "User 1",
             text: "Spoilers for the finale below", contentWarning: "TV spoilers", sensitive: true,
             boostedBy: "@confluo@mastodon.social", minutesAgo: 90, media: [
                 Media(type: .gif, url: url("gif/4.mp4"), previewUrl: url("thumb/4.png"), altText: "A cat waving"),
             ]),
        post(id: "3", platform: .mastodon, handle: "@user_2@mastodon.social", name: "مستخدم ٢",
             text: "مرحبا بالعالم 👋 Long posts, Arabic text and emoji should all wrap naturally in the card.",
             sensitive: true, minutesAgo: 60 * 26, media: [
                 Media(type: .video, url: url("video/5.mp4"), previewUrl: url("thumb/5.jpg"), altText: nil),
             ]),
        post(id: "4", platform: .instagram, handle: "confluo_demo", name: "Confluo", text: "Three photos from the lab",
             minutesAgo: 60 * 24 * 9, media: (6...8).map {
                 Media(type: .image, url: url("image/\($0).jpg"), previewUrl: nil, altText: nil)
             }),
    ]
}
#endif
