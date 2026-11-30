// Draws a Banner above the feed: an icon and message, Retry for load problems, and a close button.
import SwiftUI

struct FeedBannerView: View {
    let banner: Banner
    let onRetry: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) { message }
                .frame(maxWidth: .infinity, alignment: .leading)
            if banner.clearsOnSuccessfulLoad {
                Button("Retry", action: onRetry)
                    .buttonStyle(.bordered)
                    .controlSize(.small)
            }
            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Dismiss")
        }
        .font(.subheadline)
        .padding(12)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .padding(.horizontal)
        .padding(.top, 4)
    }

    @ViewBuilder
    private var message: some View {
        switch banner {
        case .offline:
            Label("Can't reach Confluo. Showing the posts you already have.", systemImage: "wifi.slash")
        case .upToDate:
            Label("Up to date", systemImage: "checkmark.circle.fill")
                .foregroundStyle(.green)
        case .platformErrors(let problems):
            ForEach(problems, id: \.self) { problem in
                Label {
                    Text("\(Text(problem.platform.displayName).bold()): \(problem.message)")
                } icon: {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                }
            }
        case .failed(let text):
            Label(text, systemImage: "exclamationmark.circle")
        }
    }
}

#Preview {
    VStack {
        FeedBannerView(banner: .offline, onRetry: {}, onDismiss: {})
        FeedBannerView(banner: .upToDate, onRetry: {}, onDismiss: {})
        FeedBannerView(banner: .platformErrors([
            PlatformProblem(platform: .mastodon, message: "Mastodon login expired. Reconnect the account."),
        ]), onRetry: {}, onDismiss: {})
    }
}
