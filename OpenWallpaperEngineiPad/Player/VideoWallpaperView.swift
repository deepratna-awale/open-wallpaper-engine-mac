import AVFoundation
import SwiftUI
import UIKit
import WEPlayback

/// A video wallpaper filling its view, looping without a pause (the Mac app's `GaplessLoop`).
struct VideoWallpaperView: UIViewRepresentable {
    let url: URL
    let playsSound: Bool
    let isActive: Bool

    func makeUIView(context: Context) -> PlayerLayerView {
        let view = PlayerLayerView()
        view.play(url)
        return view
    }

    func updateUIView(_ view: PlayerLayerView, context: Context) {
        view.player.isMuted = !playsSound
        if isActive {
            view.player.play()
        } else {
            view.player.pause()
        }
    }

    static func dismantleUIView(_ view: PlayerLayerView, coordinator: ()) {
        view.stop()
    }

    final class PlayerLayerView: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }

        let player = AVQueuePlayer()
        private lazy var loop = GaplessLoop(player: player)

        override init(frame: CGRect) {
            super.init(frame: frame)
            backgroundColor = .black
            player.preventsDisplaySleepDuringVideoPlayback = false
            if let playerLayer = layer as? AVPlayerLayer {
                playerLayer.player = player
                playerLayer.videoGravity = .resizeAspectFill
            }
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("PlayerLayerView is made in code")
        }

        func play(_ url: URL) {
            let asset = AVURLAsset(url: url)
            loop.play { AVPlayerItem(asset: asset) }
        }

        func stop() {
            player.pause()
            loop.clear()
        }
    }
}
