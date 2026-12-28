import AppIntents
import SwiftUI
import WidgetKit

@main
struct WhiteNoiseControlsBundle: WidgetBundle {
    var body: some Widget {
        WhiteNoiseControlWidget()
    }
}

struct WhiteNoiseControlWidget: ControlWidget {
    static let kind = "com.rohanpandula.whitenoise.control.toggle"

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: Self.kind) {
            ControlWidgetButton(action: ToggleWhiteNoiseIntent()) {
                Label("White Noise", systemImage: "waveform")
            }
        }
        .displayName("White Noise")
        .description("Play or pause background white noise.")
    }
}
