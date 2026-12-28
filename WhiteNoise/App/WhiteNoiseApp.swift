import SwiftUI

@main
struct WhiteNoiseApp: App {
    @State private var engine = WhiteNoiseEngine()

    var body: some Scene {
        WindowGroup {
            ContentView(engine: engine)
                #if DEBUG
                .task {
                    applyDebugLaunchArguments()
                }
                #endif
        }
    }

    #if DEBUG
    @MainActor
    private func applyDebugLaunchArguments() {
        let args = ProcessInfo.processInfo.arguments
        guard let index = args.firstIndex(of: "-ui-state"), args.indices.contains(index + 1) else {
            return
        }
        switch args[index + 1] {
        case "playing":
            engine.play()
        case "error":
            engine.setDebugError("Couldn't start audio playback. Another app may be using the audio session.")
        default:
            break
        }
    }
    #endif
}
