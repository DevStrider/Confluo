// A "gif" (silent MP4) that plays muted in a loop with AVQueuePlayer + AVPlayerLooper, without controls.
import AVFoundation
import SwiftUI
import UIKit

struct LoopingGifView: View {
    let url: URL
    let preview: URL?
    let label: String

    @State private var looper: GifLooper?

    var body: some View {
        ZStack {
            RemoteImage(url: preview)
            if let looper {
                PlayerLayerView(player: looper.player)
            }
        }
        .onAppear {
            let looper = self.looper ?? GifLooper(url: url)
            self.looper = looper
            looper.player.play()
        }
        .onDisappear { looper?.player.pause() }
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityAddTraits(.isImage)
    }
}

/// Owns the queue player and the looper that keeps re-queuing the same item.
@MainActor
final class GifLooper {
    let player: AVQueuePlayer
    private let looper: AVPlayerLooper

    init(url: URL) {
        let player = AVQueuePlayer()
        player.isMuted = true
        // The looper must stay alive as long as the loop should run.
        looper = AVPlayerLooper(player: player, templateItem: AVPlayerItem(url: url))
        self.player = player
    }
}

/// Shows an AVPlayer through a bare AVPlayerLayer (no playback controls).
private struct PlayerLayerView: UIViewRepresentable {
    let player: AVPlayer

    func makeUIView(context: Context) -> PlayerUIView {
        let view = PlayerUIView()
        view.playerLayer.player = player
        return view
    }

    func updateUIView(_ view: PlayerUIView, context: Context) {
        view.playerLayer.player = player
    }

    final class PlayerUIView: UIView {
        let playerLayer = AVPlayerLayer()

        override init(frame: CGRect) {
            super.init(frame: frame)
            playerLayer.videoGravity = .resizeAspectFill
            layer.addSublayer(playerLayer)
        }

        required init?(coder: NSCoder) { nil }

        override func layoutSubviews() {
            super.layoutSubviews()
            playerLayer.frame = bounds
        }
    }
}
