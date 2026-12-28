import AVFAudio
import Foundation
import Observation

@MainActor
@Observable
final class WhiteNoiseEngine {
    static let shared = WhiteNoiseEngine()

    private(set) var isPlaying: Bool = false
    private(set) var errorMessage: String? = nil

    private let session: AudioSessionControlling
    private let output: AudioOutputControlling
    private let nowPlaying: NowPlayingControlling
    private let renderKernel: NoiseRenderKernel
    private let fadeOutDuration: Duration

    @ObservationIgnored nonisolated(unsafe) private var stopTask: Task<Void, Never>?
    @ObservationIgnored private var transitionID: UInt64 = 0
    @ObservationIgnored private var wasPlayingBeforeInterruption: Bool = false
    @ObservationIgnored nonisolated(unsafe) private var observers: [NSObjectProtocol] = []

    init(
        session: AudioSessionControlling? = nil,
        output: AudioOutputControlling? = nil,
        nowPlaying: NowPlayingControlling? = nil,
        renderKernel: NoiseRenderKernel = NoiseRenderKernel(),
        fadeOutDuration: Duration = .milliseconds(300),
        observeSystemNotifications: Bool = true
    ) {
        self.session = session ?? SystemAudioSessionController()
        self.output = output ?? AVAudioOutputController()
        self.nowPlaying = nowPlaying ?? SystemNowPlayingController()
        self.renderKernel = renderKernel
        self.fadeOutDuration = fadeOutDuration

        self.nowPlaying.configureRemoteCommands(
            onPlay: { [weak self] in self?.play() },
            onPause: { [weak self] in self?.pause() },
            onToggle: { [weak self] in self?.toggle() }
        )

        if observeSystemNotifications {
            registerObservers()
        }
    }

    deinit {
        stopTask?.cancel()
        for observer in observers {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    func toggle() {
        if isPlaying {
            pause()
        } else {
            play()
        }
    }

    func play() {
        stopTask?.cancel()
        stopTask = nil
        transitionID &+= 1
        errorMessage = nil

        do {
            try session.activateForPlayback()
            if !output.isRunning {
                try output.start(renderKernel: renderKernel)
            }
            renderKernel.setTargetGain(1.0)
            isPlaying = true
            wasPlayingBeforeInterruption = false
            nowPlaying.update(isPlaying: true)
        } catch {
            isPlaying = false
            renderKernel.setTargetGain(0.0)
            output.stop()
            session.deactivate()
            nowPlaying.update(isPlaying: false)
            errorMessage = "Couldn't start audio playback. Try tapping play again."
        }
    }

    func pause(deactivateSession: Bool = true) {
        wasPlayingBeforeInterruption = false

        if !isPlaying {
            // If a prior fade-out or running graph is still pending teardown, finish it cleanly
            // instead of cancelling cleanup and stranding an active session or attached node.
            if stopTask != nil || output.isRunning {
                transitionID &+= 1
                stopTask?.cancel()
                stopTask = nil
                renderKernel.setTargetGain(0.0)
                output.stop()
                if deactivateSession {
                    session.deactivate()
                }
                nowPlaying.update(isPlaying: false)
            }
            return
        }

        transitionID &+= 1
        let currentTransition = transitionID
        stopTask?.cancel()
        stopTask = nil

        isPlaying = false
        renderKernel.setTargetGain(0.0)
        nowPlaying.update(isPlaying: false)

        let duration = fadeOutDuration
        stopTask = Task { [weak self] in
            do {
                try await Task.sleep(for: duration)
            } catch {
                return
            }
            guard let self, !Task.isCancelled else { return }
            guard self.transitionID == currentTransition, !self.isPlaying else { return }
            self.output.stop()
            if deactivateSession {
                self.session.deactivate()
            }
            self.stopTask = nil
        }
    }

    func handleInterruption(type: AVAudioSession.InterruptionType, options: AVAudioSession.InterruptionOptions) {
        switch type {
        case .began:
            wasPlayingBeforeInterruption = isPlaying
            if isPlaying {
                stopTask?.cancel()
                stopTask = nil
                transitionID &+= 1
                isPlaying = false
                renderKernel.setTargetGain(0.0)
                output.stop()
                nowPlaying.update(isPlaying: false)
            }
        case .ended:
            let shouldResume = wasPlayingBeforeInterruption && options.contains(.shouldResume)
            wasPlayingBeforeInterruption = false
            if shouldResume {
                play()
            }
        @unknown default:
            break
        }
    }

    func handleRouteChange(reason: AVAudioSession.RouteChangeReason) {
        guard reason == .oldDeviceUnavailable else { return }
        // Clear pending interruption resume intent even if currently paused/interrupted,
        // and stop immediately so audio does not spill onto device speakers during a fade-out.
        wasPlayingBeforeInterruption = false
        if isPlaying || output.isRunning || stopTask != nil {
            stopTask?.cancel()
            stopTask = nil
            transitionID &+= 1
            isPlaying = false
            renderKernel.setTargetGain(0.0)
            output.stop()
            session.deactivate()
            nowPlaying.update(isPlaying: false)
        }
    }

    func handleAudioEngineConfigurationChange(senderID: ObjectIdentifier? = nil) {
        if let senderID, let currentID = output.engineIdentifier, senderID != currentID {
            return
        }

        if !isPlaying {
            if stopTask != nil {
                stopTask?.cancel()
                stopTask = nil
                transitionID &+= 1
                renderKernel.setTargetGain(0.0)
                output.stop()
                session.deactivate()
            }
            return
        }

        do {
            output.reset()
            try output.start(renderKernel: renderKernel)
            renderKernel.setTargetGain(1.0)
        } catch {
            isPlaying = false
            renderKernel.setTargetGain(0.0)
            output.stop()
            session.deactivate()
            nowPlaying.update(isPlaying: false)
            errorMessage = "Audio output changed and couldn't resume. Tap play to retry."
        }
    }

    func handleMediaServicesReset() {
        stopTask?.cancel()
        stopTask = nil
        transitionID &+= 1
        renderKernel.setTargetGain(0.0)
        output.reset()
        isPlaying = false
        wasPlayingBeforeInterruption = false
        nowPlaying.clear()
    }

    #if DEBUG
    func setDebugError(_ message: String) {
        errorMessage = message
    }
    #endif

    private func registerObservers() {
        let center = NotificationCenter.default

        observers.append(
            center.addObserver(
                forName: AVAudioSession.interruptionNotification,
                object: nil,
                queue: nil
            ) { [weak self] notification in
                guard
                    let userInfo = notification.userInfo,
                    let typeValue = userInfo[AVAudioSessionInterruptionTypeKey] as? UInt,
                    let type = AVAudioSession.InterruptionType(rawValue: typeValue)
                else { return }
                let optionValue = userInfo[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
                let options = AVAudioSession.InterruptionOptions(rawValue: optionValue)
                Task { @MainActor [weak self] in
                    self?.handleInterruption(type: type, options: options)
                }
            }
        )

        observers.append(
            center.addObserver(
                forName: AVAudioSession.routeChangeNotification,
                object: nil,
                queue: nil
            ) { [weak self] notification in
                guard
                    let userInfo = notification.userInfo,
                    let reasonValue = userInfo[AVAudioSessionRouteChangeReasonKey] as? UInt,
                    let reason = AVAudioSession.RouteChangeReason(rawValue: reasonValue)
                else { return }
                Task { @MainActor [weak self] in
                    self?.handleRouteChange(reason: reason)
                }
            }
        )

        observers.append(
            center.addObserver(
                forName: .AVAudioEngineConfigurationChange,
                object: nil,
                queue: nil
            ) { [weak self] notification in
                let senderID = notification.object.map { ObjectIdentifier($0 as AnyObject) }
                Task { @MainActor [weak self] in
                    self?.handleAudioEngineConfigurationChange(senderID: senderID)
                }
            }
        )

        observers.append(
            center.addObserver(
                forName: AVAudioSession.mediaServicesWereResetNotification,
                object: nil,
                queue: nil
            ) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.handleMediaServicesReset()
                }
            }
        )
    }
}
