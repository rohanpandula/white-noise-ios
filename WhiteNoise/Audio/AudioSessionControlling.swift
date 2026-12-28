import AVFAudio
import Foundation

@MainActor
protocol AudioSessionControlling: AnyObject {
    func activateForPlayback() throws
    func deactivate()
}

@MainActor
final class SystemAudioSessionController: AudioSessionControlling {
    func activateForPlayback() throws {
        let session = AVAudioSession.sharedInstance()
        // Intentionally omit .mixWithOthers so Lock Screen and Control Center controls appear,
        // and playback persists when backgrounded, locked, or the Silent switch is enabled.
        try session.setCategory(.playback, mode: .default, options: [])
        try session.setActive(true)
    }

    func deactivate() {
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}

@MainActor
protocol AudioOutputControlling: AnyObject {
    var isRunning: Bool { get }
    func start(renderKernel: NoiseRenderKernel) throws
    func stop()
    func reset()
}

@MainActor
final class AVAudioOutputController: AudioOutputControlling {
    private var engine = AVAudioEngine()
    private var sourceNode: AVAudioSourceNode?

    var isRunning: Bool {
        engine.isRunning
    }

    func start(renderKernel: NoiseRenderKernel) throws {
        if engine.isRunning {
            return
        }

        let hardwareFormat = engine.outputNode.outputFormat(forBus: 0)
        let format: AVAudioFormat
        if hardwareFormat.sampleRate > 0 && hardwareFormat.channelCount > 0 {
            format = hardwareFormat
        } else {
            guard let fallback = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 2) else {
                throw NSError(
                    domain: "app.whitenoise.audio",
                    code: -1,
                    userInfo: [NSLocalizedDescriptionKey: "Unable to create fallback audio format."]
                )
            }
            format = fallback
        }

        renderKernel.prepareForStart(sampleRate: format.sampleRate)

        let node = Self.makeSourceNode(format: format, renderKernel: renderKernel)

        sourceNode = node
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: format)
        engine.prepare()
        try engine.start()
    }

    // Explicitly nonisolated so Swift 6 does not insert a @MainActor check inside
    // CoreAudio's real-time render thread callback.
    nonisolated private static func makeSourceNode(
        format: AVAudioFormat,
        renderKernel: NoiseRenderKernel
    ) -> AVAudioSourceNode {
        AVAudioSourceNode(format: format) { _, _, frameCount, audioBufferList in
            renderKernel.render(frameCount: Int(frameCount), audioBufferList: audioBufferList)
            return noErr
        }
    }

    func stop() {
        engine.stop()
        engine.reset()
        if let node = sourceNode {
            engine.detach(node)
            sourceNode = nil
        }
    }

    func reset() {
        engine.stop()
        engine.reset()
        sourceNode = nil
        engine = AVAudioEngine()
    }
}
