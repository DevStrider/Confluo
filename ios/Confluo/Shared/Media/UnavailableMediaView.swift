// Media whose file the API could not provide (url == nil): the preview plus "Open in Instagram/Mastodon".
import SwiftUI

struct UnavailableMediaView: View {
    let preview: URL?
    let platform: Platform
    let permalink: URL
    let label: String

    var body: some View {
        ZStack {
            RemoteImage(url: preview)
                .accessibilityHidden(true)
            Color.black.opacity(0.35)
            VStack(spacing: 10) {
                Text("Can't play this here")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                Link(destination: permalink) {
                    Label("Open in \(platform.displayName)", systemImage: "arrow.up.forward.app")
                }
                .buttonStyle(.borderedProminent)
                .tint(PlatformStyle.accent(for: platform))
            }
            .padding()
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(label), not available in Confluo")
    }
}
