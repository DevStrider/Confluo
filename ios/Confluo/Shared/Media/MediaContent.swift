// Decides which media view to show for one Media item, and its VoiceOver label.
import Foundation

enum MediaContent: Equatable {
    case image(URL)
    case video(URL, preview: URL?)
    /// A silent looping MP4.
    case gif(URL, preview: URL?)
    /// `url == nil`: the file can't be shown in the app (e.g. Instagram video with licensed music).
    case unavailable(preview: URL?)

    init(_ media: Media) {
        guard let url = media.url else {
            self = .unavailable(preview: media.previewUrl)
            return
        }
        switch media.type {
        case .image: self = .image(url)
        case .video: self = .video(url, preview: media.previewUrl)
        case .gif: self = .gif(url, preview: media.previewUrl)
        }
    }
}

extension Media {
    /// The alt text when the author wrote one, otherwise what kind of media it is.
    var accessibilityLabel: String {
        if let altText, !altText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return altText
        }
        switch type {
        case .image: return "Photo"
        case .video: return "Video"
        case .gif: return "Animated image"
        }
    }
}
