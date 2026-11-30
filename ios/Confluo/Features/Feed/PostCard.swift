// One post in the feed: platform accent, author, time, boost line, text (or its content warning) and media.
import SwiftUI

struct PostCard: View {
    let post: Post
    let now: Date
    /// False inside PostDetailView, so the header doesn't link to the screen we're already on.
    var linksToDetail = true

    // Not persisted: warnings and blurs come back when the app relaunches.
    @State private var showsWarnedContent = false
    @State private var revealsSensitiveMedia = false

    private var presentation: PostPresentation { PostPresentation(post: post, now: now) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let boostLine = presentation.boostLine {
                Label(boostLine, systemImage: "arrow.2.squarepath")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            if linksToDetail {
                NavigationLink(value: post) { header }
                    .buttonStyle(.plain)
            } else {
                header
            }
            if presentation.showsWarningGate && !showsWarnedContent {
                warningGate
            } else {
                content
            }
        }
        .padding()
        .background(Color(.secondarySystemGroupedBackground))
        .overlay(alignment: .leading) {
            // A thin stripe in the platform's colours tells the two feeds apart at a glance.
            Rectangle()
                .fill(PlatformStyle.gradient(for: post.platform))
                .frame(width: 4)
        }
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 10) {
            AvatarView(url: post.author.avatarUrl)
            VStack(alignment: .leading, spacing: 2) {
                Text(post.author.name)
                    .font(.headline)
                    .lineLimit(1)
                Text(post.author.handle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 4) {
                PlatformBadge(platform: post.platform)
                Text(presentation.relativeTime)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .accessibilityLabel(post.createdAt.formatted(.relative(presentation: .named)))
            }
        }
        .contentShape(Rectangle())
    }

    private var warningGate: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(post.contentWarning ?? "", systemImage: "exclamationmark.bubble.fill")
                .font(.body.weight(.semibold))
            Button("Show more") {
                withAnimation { showsWarnedContent = true }
            }
            .buttonStyle(.bordered)
            .tint(PlatformStyle.accent(for: post.platform))
        }
    }

    @ViewBuilder
    private var content: some View {
        if !post.text.isEmpty {
            Text(post.text)
                .font(.body)
                .frame(maxWidth: .infinity, alignment: .leading)
                .textSelection(.enabled)
        }
        if !post.media.isEmpty {
            CarouselView(post: post)
                .sensitiveOverlay(isHidden: presentation.blursMedia && !revealsSensitiveMedia) {
                    withAnimation { revealsSensitiveMedia = true }
                }
        }
    }
}
