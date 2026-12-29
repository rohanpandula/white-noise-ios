import SwiftUI

struct BedsideClockView: View {
    let isPlaying: Bool
    let errorMessage: String?
    let palette: WarmLightPalette
    let paneSize: CGSize

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.periodic(from: .now, by: 15)) { context in
            let fontSize = min(max(min(paneSize.width * 0.24, paneSize.height * 0.28), 32), 76)

            VStack(spacing: 14) {
                Text("WHITE NOISE")
                    .font(.footnote.weight(.medium))
                    .tracking(3.0)
                    .foregroundStyle(palette.headerText.color)
                    .dynamicTypeSize(...DynamicTypeSize.accessibility2)
                    .accessibilityAddTraits(.isHeader)
                    .opacity(isPlaying ? 0 : 1)
                    .accessibilityHidden(isPlaying)
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.3), value: isPlaying)

                Text(context.date.formatted(date: .omitted, time: .shortened))
                    .font(.system(size: fontSize, weight: .light, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(palette.clockText.color)
                    .lineLimit(1)
                    .minimumScaleFactor(0.55)
                    .accessibilityLabel("Current time, \(context.date.formatted(date: .omitted, time: .shortened))")

                Text("Tap to play")
                    .font(.subheadline)
                    .foregroundStyle(palette.idleStatusText.color)
                    .dynamicTypeSize(...DynamicTypeSize.accessibility2)
                    .opacity(isPlaying ? 0 : 1)
                    .accessibilityHidden(isPlaying)
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.3), value: isPlaying)

                if let errorMessage {
                    Text(errorMessage)
                        .font(.footnote)
                        .foregroundStyle(palette.errorText.color)
                        .multilineTextAlignment(.center)
                        .lineLimit(4)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 24)
                        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
                        .accessibilityIdentifier("errorMessageText")
                        .transition(.opacity)
                }
            }
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}
