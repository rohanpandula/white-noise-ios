import Foundation
import MediaPlayer
import UIKit

@MainActor
protocol NowPlayingControlling: AnyObject {
    func configureRemoteCommands(
        onPlay: @escaping @MainActor () -> Void,
        onPause: @escaping @MainActor () -> Void,
        onToggle: @escaping @MainActor () -> Void
    )
    func update(isPlaying: Bool)
    func clear()
}

@MainActor
final class SystemNowPlayingController: NowPlayingControlling {
    nonisolated(unsafe) private var playTarget: Any?
    nonisolated(unsafe) private var pauseTarget: Any?
    nonisolated(unsafe) private var toggleTarget: Any?
    private lazy var artwork: MPMediaItemArtwork = Self.makeArtwork()

    deinit {
        let center = MPRemoteCommandCenter.shared()
        if let playTarget {
            center.playCommand.removeTarget(playTarget)
        }
        if let pauseTarget {
            center.pauseCommand.removeTarget(pauseTarget)
        }
        if let toggleTarget {
            center.togglePlayPauseCommand.removeTarget(toggleTarget)
        }
    }

    func configureRemoteCommands(
        onPlay: @escaping @MainActor () -> Void,
        onPause: @escaping @MainActor () -> Void,
        onToggle: @escaping @MainActor () -> Void
    ) {
        let center = MPRemoteCommandCenter.shared()

        if let playTarget { center.playCommand.removeTarget(playTarget) }
        if let pauseTarget { center.pauseCommand.removeTarget(pauseTarget) }
        if let toggleTarget { center.togglePlayPauseCommand.removeTarget(toggleTarget) }

        center.playCommand.isEnabled = true
        playTarget = Self.addCommandTarget(center.playCommand, handler: onPlay)

        center.pauseCommand.isEnabled = true
        pauseTarget = Self.addCommandTarget(center.pauseCommand, handler: onPause)

        center.togglePlayPauseCommand.isEnabled = true
        toggleTarget = Self.addCommandTarget(center.togglePlayPauseCommand, handler: onToggle)

        // Disable unsupported transport controls so the Lock Screen card stays clean.
        center.nextTrackCommand.isEnabled = false
        center.previousTrackCommand.isEnabled = false
        center.skipForwardCommand.isEnabled = false
        center.skipBackwardCommand.isEnabled = false
        center.changePlaybackPositionCommand.isEnabled = false
        center.seekForwardCommand.isEnabled = false
        center.seekBackwardCommand.isEnabled = false
    }

    func update(isPlaying: Bool) {
        MPNowPlayingInfoCenter.default().nowPlayingInfo = [
            MPMediaItemPropertyTitle: "White Noise",
            MPNowPlayingInfoPropertyIsLiveStream: true,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0,
            MPMediaItemPropertyArtwork: artwork
        ]
    }

    func clear() {
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }

    // Keep MediaPlayer callback closures explicitly nonisolated so Swift 6 does not
    // inject @MainActor executor assertions when MediaPlayer invokes them on its accessQueue.
    // Dispatch asynchronously to MainActor and return .success rather than synchronously
    // blocking MediaPlayer's queue, which can deadlock MPNowPlayingInfoCenter.
    nonisolated private static func addCommandTarget(
        _ command: MPRemoteCommand,
        handler: @escaping @MainActor () -> Void
    ) -> Any {
        command.addTarget { _ in
            Task { @MainActor in
                handler()
            }
            return .success
        }
    }

    nonisolated private static func makeArtwork() -> MPMediaItemArtwork {
        let size = CGSize(width: 256, height: 256)
        let renderer = UIGraphicsImageRenderer(size: size)
        let image = renderer.image { context in
            let cg = context.cgContext
            let bounds = CGRect(origin: .zero, size: size)
            let center = CGPoint(x: size.width / 2.0, y: size.height / 2.0)

            UIColor(red: 0.035, green: 0.022, blue: 0.006, alpha: 1.0).setFill()
            context.fill(bounds)

            let outerRect = CGRect(x: center.x - 96, y: center.y - 96, width: 192, height: 192)
            cg.setStrokeColor(UIColor(red: 0.94, green: 0.64, blue: 0.14, alpha: 0.18).cgColor)
            cg.setLineWidth(1.5)
            cg.strokeEllipse(in: outerRect)

            let discRect = CGRect(x: center.x - 62, y: center.y - 62, width: 124, height: 124)
            cg.setFillColor(UIColor(red: 0.145, green: 0.095, blue: 0.028, alpha: 1.0).cgColor)
            cg.fillEllipse(in: discRect)
            cg.setStrokeColor(UIColor(red: 0.96, green: 0.70, blue: 0.18, alpha: 0.56).cgColor)
            cg.setLineWidth(2.0)
            cg.strokeEllipse(in: discRect)

            let path = CGMutablePath()
            let p1 = CGPoint(x: center.x - 16, y: center.y - 24)
            let p2 = CGPoint(x: center.x - 16, y: center.y + 24)
            let p3 = CGPoint(x: center.x + 26, y: center.y)
            path.move(to: CGPoint(x: (p1.x + p2.x) / 2.0, y: (p1.y + p2.y) / 2.0))
            path.addArc(tangent1End: p1, tangent2End: p3, radius: 5)
            path.addArc(tangent1End: p3, tangent2End: p2, radius: 5)
            path.addArc(tangent1End: p2, tangent2End: p1, radius: 5)
            path.closeSubpath()

            cg.setFillColor(UIColor(red: 0.957, green: 0.745, blue: 0.286, alpha: 1.0).cgColor)
            cg.addPath(path)
            cg.fillPath()
        }

        return MPMediaItemArtwork(boundsSize: size) { _ in image }
    }
}
