// Shows one media item with the right view: photo, video, looping gif, or the "open in app" placeholder.
import SwiftUI

struct MediaView: View {
    let media: Media
    /// "<post id>#<index>", so each video in a carousel is told apart.
    let mediaID: String
    let platform: Platform
    let permalink: URL

    var body: some View {
        // A flexible background gives the content its size; anything larger is clipped.
        Color(.secondarySystemFill)
            .overlay { content }
            .clipped()
    }

    @ViewBuilder
    private var content: some View {
        switch MediaContent(media) {
        case .image(let url):
            RemoteImage(url: url)
                .accessibilityElement()
                .accessibilityLabel(media.accessibilityLabel)
                .accessibilityAddTraits(.isImage)
        case .video(let url, let preview):
            VideoPlayerView(url: url, preview: preview, mediaID: mediaID, label: media.accessibilityLabel)
        case .gif(let url, let preview):
            LoopingGifView(url: url, preview: preview, label: media.accessibilityLabel)
        case .unavailable(let preview):
            UnavailableMediaView(preview: preview, platform: platform, permalink: permalink,
                                 label: media.accessibilityLabel)
        }
    }
}
