// Colours and the small logo that tell Instagram and Mastodon apart everywhere in the app.
import SwiftUI

enum PlatformStyle {
    /// A single colour for text and tints: Instagram magenta, Mastodon indigo.
    static func accent(for platform: Platform) -> Color {
        switch platform {
        case .instagram: Color(red: 0.84, green: 0.16, blue: 0.46)
        case .mastodon: .indigo
        }
    }

    /// The fill behind the logo: Instagram magenta→orange, Mastodon indigo.
    static func gradient(for platform: Platform) -> LinearGradient {
        let colors: [Color] = switch platform {
        case .instagram: [Color(red: 0.76, green: 0.21, blue: 0.52), Color(red: 0.97, green: 0.47, blue: 0.22)]
        case .mastodon: [Color(red: 0.39, green: 0.39, blue: 1.0), .indigo]
        }
        return LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    /// A generic SF Symbol for each platform (no trademarked artwork is bundled).
    static func logo(for platform: Platform) -> Image {
        switch platform {
        case .instagram: Image(systemName: "camera")
        case .mastodon: Image(systemName: "bubble.left.and.bubble.right.fill")
        }
    }
}

/// The platform's symbol on its gradient, in a rounded square that scales with Dynamic Type.
struct PlatformLogo: View {
    let platform: Platform
    @ScaledMetric private var size: CGFloat

    init(_ platform: Platform, size: CGFloat = 28) {
        self.platform = platform
        _size = ScaledMetric(wrappedValue: size)
    }

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
            .fill(PlatformStyle.gradient(for: platform))
            .frame(width: size, height: size)
            .overlay {
                PlatformStyle.logo(for: platform)
                    .font(.system(size: size * 0.5, weight: .semibold))
                    .foregroundStyle(.white)
            }
            .accessibilityElement()
            .accessibilityLabel(platform.displayName)
    }
}

/// A small "logo + name" label, e.g. at the top of a post card.
struct PlatformBadge: View {
    let platform: Platform

    var body: some View {
        HStack(spacing: 4) {
            PlatformLogo(platform, size: 16)
            Text(platform.displayName)
                .font(.caption.weight(.semibold))
                .foregroundStyle(PlatformStyle.accent(for: platform))
        }
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    VStack(spacing: 16) {
        ForEach(Platform.allCases) { platform in
            HStack { PlatformLogo(platform, size: 44); PlatformBadge(platform: platform) }
        }
    }
}
