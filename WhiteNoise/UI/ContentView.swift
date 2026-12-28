import SwiftUI

struct ContentView: View {
    let engine: WhiteNoiseEngine

    private let backgroundBase = Color(red: 0.035, green: 0.039, blue: 0.051) // #090A0D
    private let ivoryColor = Color(red: 0.949, green: 0.945, blue: 0.925)     // #F2F1EC
    private let errorAmber = Color(red: 0.93, green: 0.72, blue: 0.44)

    var body: some View {
        ZStack {
            backgroundBase
                .ignoresSafeArea()

            // Subtle ambient veil behind center that warms slightly during playback.
            RadialGradient(
                colors: [
                    Color(red: 0.18, green: 0.21, blue: 0.29).opacity(engine.isPlaying ? 0.28 : 0.10),
                    Color.clear
                ],
                center: .center,
                startRadius: 20,
                endRadius: 360
            )
            .ignoresSafeArea()
            .animation(.easeOut(duration: 0.45), value: engine.isPlaying)

            GeometryReader { geo in
                let base = min(geo.size.width * 0.56, geo.size.height * 0.32)
                let diameter = min(max(base, 176), 248)

                VStack(spacing: 0) {
                    Spacer(minLength: 24)

                    Text("WHITE NOISE")
                        .font(.footnote.weight(.medium))
                        .tracking(3.0)
                        .foregroundStyle(Color.white.opacity(0.60))
                        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
                        .accessibilityAddTraits(.isHeader)

                    Spacer()

                    PlayButtonView(
                        isPlaying: engine.isPlaying,
                        diameter: diameter,
                        action: { engine.toggle() }
                    )

                    Spacer()

                    // Fixed-height bottom status slot so the big play button never shifts vertically.
                    VStack(spacing: 12) {
                        HStack(spacing: 8) {
                            if engine.isPlaying {
                                Circle()
                                    .fill(ivoryColor.opacity(0.88))
                                    .frame(width: 6, height: 6)
                                    .transition(.opacity)
                            }
                            Text(engine.isPlaying ? "Playing" : "Tap to play")
                                .font(.subheadline)
                                .foregroundStyle(Color.white.opacity(engine.isPlaying ? 0.84 : 0.60))
                                .dynamicTypeSize(...DynamicTypeSize.accessibility2)
                        }
                        .animation(.easeOut(duration: 0.22), value: engine.isPlaying)

                        if let errorMessage = engine.errorMessage {
                            Text(errorMessage)
                                .font(.footnote)
                                .foregroundStyle(errorAmber.opacity(0.95))
                                .multilineTextAlignment(.center)
                                .lineLimit(4)
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.horizontal, 32)
                                .dynamicTypeSize(...DynamicTypeSize.accessibility2)
                                .accessibilityIdentifier("errorMessageText")
                                .transition(.opacity)
                        }
                    }
                    .frame(minHeight: 72, alignment: .top)
                    .animation(.easeOut(duration: 0.2), value: engine.errorMessage)

                    Spacer(minLength: 16)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .preferredColorScheme(.dark)
        .onChange(of: engine.errorMessage) { _, newValue in
            if let message = newValue {
                AccessibilityNotification.Announcement(message).post()
            }
        }
    }
}
