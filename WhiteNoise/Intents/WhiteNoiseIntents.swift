import AppIntents
import Foundation

enum WhiteNoiseIntentError: Swift.Error, CustomLocalizedStringResourceConvertible {
    case playbackFailed(String)

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .playbackFailed(let message):
            return "\(message)"
        }
    }
}

struct ToggleWhiteNoiseIntent: AudioPlaybackIntent {
    static let title: LocalizedStringResource = "Toggle White Noise"
    static let description = IntentDescription("Starts or pauses background white noise.")
    static let openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult {
        #if WHITE_NOISE_APP
        let failureMessage: String? = await MainActor.run {
            let engine = WhiteNoiseEngine.shared
            let wasPlaying = engine.isPlaying
            engine.toggle()
            if !wasPlaying && !engine.isPlaying {
                return engine.errorMessage ?? "Couldn't start audio playback."
            }
            return nil
        }
        if let failureMessage {
            throw WhiteNoiseIntentError.playbackFailed(failureMessage)
        }
        #endif
        return .result()
    }
}

#if WHITE_NOISE_APP
struct StartWhiteNoiseIntent: AudioPlaybackIntent {
    static let title: LocalizedStringResource = "Play White Noise"
    static let description = IntentDescription("Starts continuous background white noise.")
    static let openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult {
        let failureMessage: String? = await MainActor.run {
            let engine = WhiteNoiseEngine.shared
            engine.play()
            return engine.isPlaying ? nil : (engine.errorMessage ?? "Couldn't start audio playback.")
        }
        if let failureMessage {
            throw WhiteNoiseIntentError.playbackFailed(failureMessage)
        }
        return .result()
    }
}

struct StopWhiteNoiseIntent: AudioPlaybackIntent {
    static let title: LocalizedStringResource = "Stop White Noise"
    static let description = IntentDescription("Pauses background white noise.")
    static let openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult {
        await MainActor.run {
            WhiteNoiseEngine.shared.pause()
        }
        return .result()
    }
}

struct WhiteNoiseShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: ToggleWhiteNoiseIntent(),
            phrases: [
                "Toggle \(.applicationName)",
                "Toggle white noise in \(.applicationName)"
            ],
            shortTitle: "Toggle White Noise",
            systemImageName: "waveform"
        )
        AppShortcut(
            intent: StartWhiteNoiseIntent(),
            phrases: [
                "Play \(.applicationName)",
                "Start \(.applicationName)"
            ],
            shortTitle: "Play White Noise",
            systemImageName: "play.fill"
        )
        AppShortcut(
            intent: StopWhiteNoiseIntent(),
            phrases: [
                "Stop \(.applicationName)",
                "Pause \(.applicationName)"
            ],
            shortTitle: "Stop White Noise",
            systemImageName: "pause.fill"
        )
    }
}
#endif
