import SwiftUI

struct TactileCircleButtonStyle: ButtonStyle {
    let reduceMotion: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(!reduceMotion && configuration.isPressed ? 0.95 : 1.0)
            .opacity(reduceMotion && configuration.isPressed ? 0.85 : 1.0)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: configuration.isPressed)
    }
}

struct PlayButtonView: View {
    let isPlaying: Bool
    let diameter: CGFloat
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isBreathing = false

    private let ivoryColor = Color(red: 0.965, green: 0.961, blue: 0.941)

    var body: some View {
        Button(action: action) {
            ZStack {
                // Soft ambient dark-bedroom radial glow when playing.
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                Color(red: 0.85, green: 0.88, blue: 0.96).opacity(isPlaying ? 0.15 : 0.0),
                                Color.clear
                            ],
                            center: .center,
                            startRadius: diameter * 0.25,
                            endRadius: diameter * 0.95
                        )
                    )
                    .frame(width: diameter * 1.9, height: diameter * 1.9)
                    .allowsHitTesting(false)

                // Outer concentric aura ring.
                Circle()
                    .stroke(Color.white.opacity(isPlaying ? 0.09 : 0.0), lineWidth: 1)
                    .frame(width: diameter, height: diameter)
                    .scaleEffect(auraScale(outer: true))
                    .opacity(isPlaying ? 1.0 : 0.0)
                    .allowsHitTesting(false)

                // Inner concentric aura ring.
                Circle()
                    .stroke(Color.white.opacity(isPlaying ? 0.16 : 0.0), lineWidth: 1)
                    .frame(width: diameter, height: diameter)
                    .scaleEffect(auraScale(outer: false))
                    .opacity(isPlaying ? 1.0 : 0.0)
                    .allowsHitTesting(false)

                // Main tactile circular surface.
                Circle()
                    .fill(surfaceGradient)
                    .frame(width: diameter, height: diameter)
                    .overlay(
                        Circle()
                            .stroke(rimColor, lineWidth: 1.5)
                    )
                    .overlay(
                        // Subtle inner top highlight for tactile physical depth.
                        Circle()
                            .stroke(
                                LinearGradient(
                                    colors: [
                                        Color.white.opacity(isPlaying ? 0.16 : 0.09),
                                        Color.clear,
                                        Color.clear
                                    ],
                                    startPoint: .top,
                                    endPoint: .bottom
                                ),
                                lineWidth: 1
                            )
                            .padding(1.5)
                    )
                    .shadow(
                        color: Color.black.opacity(0.55),
                        radius: isPlaying ? 28 : 24,
                        x: 0,
                        y: isPlaying ? 14 : 12
                    )

                // Optically centered Play / Pause glyph.
                Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: diameter * 0.28, weight: .semibold))
                    .foregroundStyle(ivoryColor)
                    .offset(x: isPlaying ? 0 : diameter * 0.025)
                    .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace.offUp))
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: isPlaying)
            }
            .frame(width: diameter, height: diameter)
            .contentShape(Circle())
        }
        .buttonStyle(TactileCircleButtonStyle(reduceMotion: reduceMotion))
        .sensoryFeedback(.impact(weight: .medium, intensity: 0.85), trigger: isPlaying)
        .accessibilityLabel(isPlaying ? "Pause white noise" : "Play white noise")
        .accessibilityHint(
            isPlaying
                ? "Stops background white noise"
                : "Starts continuous white noise in the background"
        )
        .accessibilityIdentifier("mainPlayButton")
        .onAppear {
            syncBreathingAnimation(playing: isPlaying)
        }
        .onChange(of: isPlaying) { _, newValue in
            syncBreathingAnimation(playing: newValue)
        }
        .onChange(of: reduceMotion) { _, _ in
            syncBreathingAnimation(playing: isPlaying)
        }
    }

    private func auraScale(outer: Bool) -> CGFloat {
        guard isPlaying else { return 0.96 }
        if reduceMotion {
            return outer ? 1.18 : 1.09
        }
        if outer {
            return isBreathing ? 1.32 : 1.14
        } else {
            return isBreathing ? 1.18 : 1.04
        }
    }

    private var surfaceGradient: LinearGradient {
        if isPlaying {
            return LinearGradient(
                colors: [
                    Color(red: 0.141, green: 0.161, blue: 0.212), // #242936
                    Color(red: 0.102, green: 0.118, blue: 0.157)  // #1A1E28
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        } else {
            return LinearGradient(
                colors: [
                    Color(red: 0.098, green: 0.110, blue: 0.141), // #191C24
                    Color(red: 0.071, green: 0.078, blue: 0.106)  // #12141B
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        }
    }

    private var rimColor: Color {
        if isPlaying {
            return Color(red: 0.949, green: 0.945, blue: 0.925).opacity(0.52)
        } else {
            return Color.white.opacity(0.13)
        }
    }

    private func syncBreathingAnimation(playing: Bool) {
        guard playing, !reduceMotion else {
            withAnimation(.easeOut(duration: 0.25)) {
                isBreathing = false
            }
            return
        }
        isBreathing = false
        withAnimation(.easeInOut(duration: 4.2).repeatForever(autoreverses: true)) {
            isBreathing = true
        }
    }
}
