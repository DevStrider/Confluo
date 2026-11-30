// A feed video: preview with a play button; tapping plays it with AVKit and pauses any other video.
import AVKit
import SwiftUI

struct VideoPlayerView: View {
    let url: URL
    let preview: URL?
    let mediaID: String
    let label: String

    @Environment(PlaybackCoordinator.self) private var coordinator
    /// Created on the first tap, so scrolling past videos downloads nothing.
    @State private var player: AVPlayer?

    var body: some View {
        ZStack {
            if coordinator.isActive(mediaID), let player {
                VideoPlayer(player: player)
            } else {
                Button(action: start) {
                    ZStack {
                        RemoteImage(url: preview)
                        Image(systemName: "play.circle.fill")
                            .font(.system(size: 56))
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(.white, .black.opacity(0.45))
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Play video")
                .accessibilityValue(label)
            }
        }
        // Another video started: pause this one (its preview comes back).
        .onChange(of: coordinator.activeMediaID) { _, active in
            if active != mediaID { player?.pause() }
        }
        .onDisappear {
            player?.pause()
            coordinator.stop(mediaID)
        }
    }

    private func start() {
        let player = self.player ?? AVPlayer(url: url)
        self.player = player
        coordinator.play(mediaID)
        player.play()
    }
}
