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
    let palette: WarmLightPalette
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isBreathing = false

    var body: some View {
        Button(action: action) {
            ZStack {
                // Soft warm candle-amber ambient glow behind the button when playing.
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                palette.ambientGlow.color.opacity(isPlaying ? palette.ambientGlowPlayingOpacity : 0.0),
                                Color.clear
                            ],
                            center: .center,
                            startRadius: diameter * 0.22,
                            endRadius: diameter * 0.95
                        )
                    )
                    .frame(width: diameter * 1.9, height: diameter * 1.9)
                    .allowsHitTesting(false)

                // Outer concentric warm-amber aura ring.
                Circle()
                    .stroke(palette.auraOuter.color, lineWidth: 1)
                    .frame(width: diameter, height: diameter)
                    .scaleEffect(auraScale(outer: true))
                    .opacity(isPlaying ? 1.0 : 0.0)
                    .allowsHitTesting(false)

                // Inner concentric warm-amber aura ring.
                Circle()
                    .stroke(palette.auraInner.color, lineWidth: 1)
                    .frame(width: diameter, height: diameter)
                    .scaleEffect(auraScale(outer: false))
                    .opacity(isPlaying ? 1.0 : 0.0)
                    .allowsHitTesting(false)

                // Main tactile circular surface in low-blue warm bronze-charcoal.
                Circle()
                    .fill(surfaceGradient)
                    .frame(width: diameter, height: diameter)
                    .overlay(
                        Circle()
                            .stroke(rimColor, lineWidth: 1.5)
                    )
                    .overlay(
                        // Subtle warm inner top sheen for tactile depth.
                        Circle()
                            .stroke(
                                LinearGradient(
                                    colors: [
                                        palette.buttonTopSheen.color.opacity(isPlaying ? 0.18 : 0.10),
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
                        color: Color.black.opacity(0.60),
                        radius: isPlaying ? 28 : 24,
                        x: 0,
                        y: isPlaying ? 14 : 12
                    )

                // Optically centered warm-amber Play / Pause glyph.
                Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: diameter * 0.28, weight: .semibold))
                    .foregroundStyle(palette.glyph.color)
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
            return isBreathing ? 1.30 : 1.14
        } else {
            return isBreathing ? 1.16 : 1.04
        }
    }

    private var surfaceGradient: LinearGradient {
        if isPlaying {
            return LinearGradient(
                colors: [
                    palette.buttonPlayingTop.color,
                    palette.buttonPlayingBottom.color
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        } else {
            return LinearGradient(
                colors: [
                    palette.buttonPausedTop.color,
                    palette.buttonPausedBottom.color
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        }
    }

    private var rimColor: Color {
        isPlaying ? palette.buttonPlayingRim.color : palette.buttonPausedRim.color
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
