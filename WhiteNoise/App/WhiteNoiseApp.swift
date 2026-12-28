import SwiftUI

@main
struct WhiteNoiseApp: App {
    @State private var engine = WhiteNoiseEngine.shared
    @State private var lightController = AdaptiveLightController()
    @State private var blackoutController = FaceDownBlackoutController()
    @State private var hingeMonitor = DuoHingeMonitor()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            ContentView(
                engine: engine,
                lightController: lightController,
                blackoutController: blackoutController,
                hingeMonitor: hingeMonitor
            )
            .task {
                #if DEBUG
                applyDebugLaunchArguments()
                #endif
                lightController.handleScenePhase(scenePhase)
                blackoutController.update(
                    isPlaying: engine.isPlaying,
                    isForegroundActive: scenePhase == .active
                )
            }
            .onChange(of: scenePhase) { _, newPhase in
                lightController.handleScenePhase(newPhase)
                blackoutController.update(
                    isPlaying: engine.isPlaying,
                    isForegroundActive: newPhase == .active
                )
            }
            .onChange(of: engine.isPlaying) { _, isPlaying in
                blackoutController.update(
                    isPlaying: isPlaying,
                    isForegroundActive: scenePhase == .active
                )
            }
        }
    }

    #if DEBUG
    @MainActor
    private func applyDebugLaunchArguments() {
        let args = ProcessInfo.processInfo.arguments

        if let index = args.firstIndex(of: "-light-level"), args.indices.contains(index + 1) {
            switch args[index + 1] {
            case "dark":
                lightController.setDebugLightLevel(0.0)
            case "dim":
                lightController.setDebugLightLevel(0.35)
            case "bright":
                lightController.setDebugLightLevel(1.0)
            default:
                if let value = Double(args[index + 1]) {
                    lightController.setDebugLightLevel(value)
                }
            }
        }

        if let index = args.firstIndex(of: "-duo-posture"), args.indices.contains(index + 1) {
            hingeMonitor.debugPosture = DuoDebugPosture(rawValue: args[index + 1])
        }

        if let index = args.firstIndex(of: "-ui-state"), args.indices.contains(index + 1) {
            switch args[index + 1] {
            case "playing":
                engine.play()
            case "error":
                engine.setDebugError("Couldn't start audio playback. Another app may be using the audio session.")
            case "blackout":
                engine.play()
                blackoutController.setDebugBlackout(true)
            default:
                break
            }
        }
    }
    #endif
}
