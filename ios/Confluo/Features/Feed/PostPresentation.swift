// Display decisions for one post card (relative time, warning gate, blur, boost line), kept out of the view so they can be tested.
import Foundation

struct PostPresentation {
    let post: Post
    let now: Date

    init(post: Post, now: Date) {
        self.post = post
        self.now = now
    }

    /// Compact age like social apps show it: "now", "5m", "3h", "2d", then the date.
    var relativeTime: String {
        // max(0, …): a phone clock slightly behind the server must not show a negative age.
        let seconds = max(0, now.timeIntervalSince(post.createdAt))
        switch seconds {
        case ..<60: return "now"
        case ..<3_600: return "\(Int(seconds / 60))m"
        case ..<86_400: return "\(Int(seconds / 3_600))h"
        case ..<(7 * 86_400): return "\(Int(seconds / 86_400))d"
        default: return post.createdAt.formatted(.dateTime.day().month(.abbreviated))
        }
    }

    /// With a content warning, the card shows only the warning and a "Show more" button.
    var showsWarningGate: Bool {
        guard let warning = post.contentWarning else { return false }
        return !warning.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// Sensitive media stays blurred until tapped.
    var blursMedia: Bool { post.sensitive && !post.media.isEmpty }

    /// e.g. "Boosted by @confluo@mastodon.social" (Mastodon boosts only).
    var boostLine: String? { post.boostedBy.map { "Boosted by \($0)" } }
}
