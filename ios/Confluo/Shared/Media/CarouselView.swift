// A post's media: one item as is, several as a swipeable paged TabView with a page indicator.
import SwiftUI

struct CarouselView: View {
    let post: Post

    var body: some View {
        Group {
            if post.media.count == 1, let only = post.media.first {
                item(only, index: 0)
            } else {
                TabView {
                    ForEach(Array(post.media.enumerated()), id: \.offset) { index, media in
                        item(media, index: index)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .always))
                .indexViewStyle(.page(backgroundDisplayMode: .always))
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func item(_ media: Media, index: Int) -> some View {
        MediaView(media: media, mediaID: "\(post.id)#\(index)", platform: post.platform, permalink: post.permalink)
    }
}
