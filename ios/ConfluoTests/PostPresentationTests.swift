// Checks the display decisions for a post card: warning gate, blur, boost line, time, media choice.
import XCTest
@testable import Confluo

private let created = utcDate(2026, 12, 2, 18, 0)

private func makePost(contentWarning: String? = nil, sensitive: Bool = false, boostedBy: String? = nil,
                      media: [Media] = []) -> Post {
    Post(id: "1", platform: .mastodon, platformPostId: "p1",
         author: PostAuthor(id: "a", handle: "@x@mastodon.social", name: "X", avatarUrl: nil),
         text: "Hello", contentWarning: contentWarning, sensitive: sensitive, boostedBy: boostedBy,
         permalink: URL(string: "https://mastodon.social/@x/1")!, createdAt: created, editedAt: nil, media: media)
}

private let photo = Media(type: .image, url: URL(string: "https://media.example.invalid/1.jpg"),
                          previewUrl: nil, altText: "A sunset over the campus")
private let preview = URL(string: "https://media.example.invalid/thumb.jpg")!

final class PostPresentationTests: XCTestCase {
    func testWarningGateWhenContentWarningPresent() {
        XCTAssertTrue(PostPresentation(post: makePost(contentWarning: "TV spoilers"), now: created).showsWarningGate)
        XCTAssertFalse(PostPresentation(post: makePost(contentWarning: nil), now: created).showsWarningGate)
        XCTAssertFalse(PostPresentation(post: makePost(contentWarning: "  "), now: created).showsWarningGate)
    }

    func testBlurWhenSensitive() {
        XCTAssertTrue(PostPresentation(post: makePost(sensitive: true, media: [photo]), now: created).blursMedia)
        XCTAssertFalse(PostPresentation(post: makePost(sensitive: false, media: [photo]), now: created).blursMedia)
        XCTAssertFalse(PostPresentation(post: makePost(sensitive: true, media: []), now: created).blursMedia)
    }

    func testBoostLine() {
        XCTAssertEqual(PostPresentation(post: makePost(boostedBy: "@x@mastodon.social"), now: created).boostLine,
                       "Boosted by @x@mastodon.social")
        XCTAssertNil(PostPresentation(post: makePost(boostedBy: nil), now: created).boostLine)
    }

    func testRelativeTime() {
        let post = makePost()
        XCTAssertEqual(PostPresentation(post: post, now: created.addingTimeInterval(30)).relativeTime, "now")
        XCTAssertEqual(PostPresentation(post: post, now: created.addingTimeInterval(5 * 60)).relativeTime, "5m")
        XCTAssertEqual(PostPresentation(post: post, now: created.addingTimeInterval(3 * 3600)).relativeTime, "3h")
        XCTAssertEqual(PostPresentation(post: post, now: created.addingTimeInterval(2 * 86400)).relativeTime, "2d")
        // A clock slightly behind the server must not show a negative age.
        XCTAssertEqual(PostPresentation(post: post, now: created.addingTimeInterval(-90)).relativeTime, "now")
    }

    func testUnavailableMediaChosenWhenURLNil() {
        let video = URL(string: "https://media.example.invalid/v.mp4")!
        XCTAssertEqual(MediaContent(Media(type: .video, url: nil, previewUrl: preview, altText: nil)),
                       .unavailable(preview: preview))
        XCTAssertEqual(MediaContent(Media(type: .image, url: nil, previewUrl: nil, altText: nil)),
                       .unavailable(preview: nil))
        XCTAssertEqual(MediaContent(Media(type: .video, url: video, previewUrl: preview, altText: nil)),
                       .video(video, preview: preview))
        XCTAssertEqual(MediaContent(Media(type: .gif, url: video, previewUrl: preview, altText: nil)),
                       .gif(video, preview: preview))
        XCTAssertEqual(MediaContent(photo), .image(photo.url!))
    }

    func testAltTextIsTheAccessibilityLabel() {
        XCTAssertEqual(photo.accessibilityLabel, "A sunset over the campus")
        XCTAssertEqual(Media(type: .image, url: nil, previewUrl: nil, altText: nil).accessibilityLabel, "Photo")
        XCTAssertEqual(Media(type: .video, url: nil, previewUrl: nil, altText: " ").accessibilityLabel, "Video")
        XCTAssertEqual(Media(type: .gif, url: nil, previewUrl: nil, altText: nil).accessibilityLabel, "Animated image")
    }

    func testFixturePostsFromAPIExample() throws {
        let page = try JSONCoding.decoder.decode(FeedPage.self, from: Fixture.data("FeedPage"))
        let instagram = PostPresentation(post: page.posts[0], now: page.posts[0].createdAt)
        XCTAssertFalse(instagram.showsWarningGate)
        XCTAssertFalse(instagram.blursMedia)
        XCTAssertEqual(MediaContent(page.posts[0].media[1]),
                       .unavailable(preview: URL(string: "https://media.example.invalid/thumb/2.jpg")))

        let mastodon = PostPresentation(post: page.posts[1], now: page.posts[1].createdAt)
        XCTAssertTrue(mastodon.showsWarningGate)
        XCTAssertTrue(mastodon.blursMedia)
        XCTAssertEqual(mastodon.boostLine, "Boosted by @confluo@mastodon.social")
    }
}

@MainActor
final class PlaybackCoordinatorTests: XCTestCase {
    func testOnlyOneVideoIsActive() {
        let coordinator = PlaybackCoordinator()
        coordinator.play("1#0")
        coordinator.play("2#0")
        XCTAssertEqual(coordinator.activeMediaID, "2#0")
        XCTAssertFalse(coordinator.isActive("1#0"))

        coordinator.stop("1#0")  // Stopping a video that is not active changes nothing.
        XCTAssertEqual(coordinator.activeMediaID, "2#0")

        coordinator.stop("2#0")
        XCTAssertNil(coordinator.activeMediaID)
    }
}
