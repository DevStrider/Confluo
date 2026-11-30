// One post on its own screen: the full card, its timestamps and a link to the original.
import SwiftUI

struct PostDetailView: View {
    let post: Post

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                PostCard(post: post, now: .now, linksToDetail: false)

                VStack(alignment: .leading, spacing: 6) {
                    LabeledContent("Posted", value: post.createdAt.formatted(date: .abbreviated, time: .shortened))
                    if let editedAt = post.editedAt {
                        LabeledContent("Edited", value: editedAt.formatted(date: .abbreviated, time: .shortened))
                    }
                }
                .font(.subheadline)
                .padding(.horizontal)

                Link(destination: post.permalink) {
                    Label("Open in \(post.platform.displayName)", systemImage: "arrow.up.forward.app")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(PlatformStyle.accent(for: post.platform))
            }
            .padding()
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle(post.platform.displayName)
        .navigationBarTitleDisplayMode(.inline)
    }
}
