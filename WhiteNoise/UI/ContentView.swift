import SwiftUI

struct ContentView: View {
    let engine: WhiteNoiseEngine
    let lightController: AdaptiveLightController
    let blackoutController: FaceDownBlackoutController
    let hingeMonitor: DuoHingeMonitor

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showPrivacySheet = false

    var body: some View {
        let palette = lightController.palette

        ZStack {
            palette.backgroundBase.color
                .ignoresSafeArea()

            GeometryReader { geo in
                let divisionRegions = Self.divisionRegions(in: geo)
                let debugPosture: DuoDebugPosture? = {
                    #if DEBUG
                    return hingeMonitor.debugPosture
                    #else
                    return nil
                    #endif
                }()
                let mode = DuoLayoutResolver.resolve(
                    size: geo.size,
                    hingeStatus: hingeMonitor.status,
                    divisionRegions: divisionRegions,
                    debugOverride: debugPosture
                )

                ZStack {
                    // Ambient candle-amber veil centered on the active Play button pane
                    // (keeps alignment dead-center even when iPhone Duo's vertical status rail offsets safe area).
                    ambientVeil(mode: mode, size: geo.size, palette: palette)
                        .allowsHitTesting(false)

                    switch mode {
                    case .singlePane:
                        singlePaneLayout(size: geo.size, palette: palette)
                    case .flexTabletop(let splitY, let hingeHeight):
                        tabletopLayout(size: geo.size, splitY: splitY, hingeHeight: hingeHeight, palette: palette)
                    case .flexBook(let splitX, let hingeWidth):
                        bookLayout(size: geo.size, splitX: splitX, hingeWidth: hingeWidth, palette: palette)
                    }
                }
                .onChange(of: geo.size) { _, _ in
                    lightController.handleDisplayTransition()
                }
            }
            .animation(.easeOut(duration: 0.45), value: lightController.lightLevel)

            // Pure OLED blackout curtain when the phone is placed face-down while playing.
            if blackoutController.isBlackedOut {
                Color.black
                    .ignoresSafeArea()
                    .accessibilityLabel("Screen dimmed while phone is face down")
                    .accessibilityIdentifier("faceDownBlackoutView")
                    .transition(.opacity)
            }
        }
        .background(HingeObserverView(monitor: hingeMonitor))
        .animation(.easeOut(duration: 0.25), value: blackoutController.isBlackedOut)
        .preferredColorScheme(.dark)
        .onChange(of: engine.errorMessage) { _, newValue in
            if let message = newValue {
                AccessibilityNotification.Announcement(message).post()
            }
        }
        .sheet(isPresented: $showPrivacySheet) {
            PrivacySheetView(palette: palette)
        }
    }

    @ViewBuilder
    private func singlePaneLayout(size: CGSize, palette: WarmLightPalette) -> some View {
        let base = min(size.width * 0.56, size.height * 0.32)
        let diameter = min(max(base, 176), 248)

        VStack(spacing: 0) {
            Spacer(minLength: 24)

            Text("WHITE NOISE")
                .font(.footnote.weight(.medium))
                .tracking(3.0)
                .foregroundStyle(palette.headerText.color)
                .dynamicTypeSize(...DynamicTypeSize.accessibility2)
                .accessibilityAddTraits(.isHeader)
                .opacity(engine.isPlaying ? 0 : 1)
                .accessibilityHidden(engine.isPlaying)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.3), value: engine.isPlaying)

            Spacer()

            PlayButtonView(
                isPlaying: engine.isPlaying,
                diameter: diameter,
                palette: palette,
                action: { engine.toggle() }
            )

            Spacer()

            // Fixed-height bottom status slot so the big play button never shifts vertically.
            VStack(spacing: 12) {
                Text("Tap to play")
                    .font(.subheadline)
                    .foregroundStyle(palette.idleStatusText.color)
                    .dynamicTypeSize(...DynamicTypeSize.accessibility2)
                    .opacity(engine.isPlaying ? 0 : 1)
                    .accessibilityHidden(engine.isPlaying)
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.3), value: engine.isPlaying)

                if let errorMessage = engine.errorMessage {
                    Text(errorMessage)
                        .font(.footnote)
                        .foregroundStyle(palette.errorText.color)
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

            Button {
                showPrivacySheet = true
            } label: {
                Text("Privacy")
                    .font(.caption)
                    .foregroundStyle(palette.headerText.color)
                    .dynamicTypeSize(...DynamicTypeSize.accessibility2)
                    .padding(.vertical, 6)
                    .padding(.horizontal, 12)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Shows how White Noise protects your privacy")
            .accessibilityIdentifier("privacyPolicyButton")
            .padding(.bottom, 8)
            .opacity(engine.isPlaying ? 0 : 1)
            .allowsHitTesting(!engine.isPlaying)
            .accessibilityHidden(engine.isPlaying)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.3), value: engine.isPlaying)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private func tabletopLayout(size: CGSize, splitY: CGFloat, hingeHeight: CGFloat, palette: WarmLightPalette) -> some View {
        let topHeight = max(0, splitY)
        let bottomHeight = max(0, size.height - splitY - hingeHeight)
        let diameter = min(max(min(size.width * 0.44, bottomHeight * 0.62), 148), 224)

        VStack(spacing: 0) {
            BedsideClockView(
                isPlaying: engine.isPlaying,
                errorMessage: engine.errorMessage,
                palette: palette,
                paneSize: CGSize(width: size.width, height: topHeight)
            )
            .frame(width: size.width, height: topHeight)

            Color.clear
                .frame(height: hingeHeight)
                .accessibilityHidden(true)

            ZStack {
                PlayButtonView(
                    isPlaying: engine.isPlaying,
                    diameter: diameter,
                    palette: palette,
                    action: { engine.toggle() }
                )
            }
            .frame(width: size.width, height: bottomHeight)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private func bookLayout(size: CGSize, splitX: CGFloat, hingeWidth: CGFloat, palette: WarmLightPalette) -> some View {
        let leftWidth = max(0, splitX)
        let rightWidth = max(0, size.width - splitX - hingeWidth)
        let diameter = min(max(min(rightWidth * 0.68, size.height * 0.34), 148), 224)

        HStack(spacing: 0) {
            BedsideClockView(
                isPlaying: engine.isPlaying,
                errorMessage: engine.errorMessage,
                palette: palette,
                paneSize: CGSize(width: leftWidth, height: size.height)
            )
            .frame(width: leftWidth, height: size.height)

            Color.clear
                .frame(width: hingeWidth)
                .accessibilityHidden(true)

            ZStack {
                PlayButtonView(
                    isPlaying: engine.isPlaying,
                    diameter: diameter,
                    palette: palette,
                    action: { engine.toggle() }
                )
            }
            .frame(width: rightWidth, height: size.height)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private func ambientVeil(mode: DuoLayoutMode, size: CGSize, palette: WarmLightPalette) -> some View {
        let center: UnitPoint = {
            guard size.width > 0, size.height > 0 else { return .center }
            switch mode {
            case .singlePane:
                return .center
            case .flexTabletop(let splitY, let hingeHeight):
                let bottomTop = splitY + hingeHeight
                let bottomCenterY = bottomTop + max(0, size.height - bottomTop) * 0.5
                return UnitPoint(x: 0.5, y: bottomCenterY / size.height)
            case .flexBook(let splitX, let hingeWidth):
                let rightLeft = splitX + hingeWidth
                let rightCenterX = rightLeft + max(0, size.width - rightLeft) * 0.5
                return UnitPoint(x: rightCenterX / size.width, y: 0.5)
            }
        }()

        RadialGradient(
            colors: [
                palette.ambientGlow.color.opacity(
                    engine.isPlaying ? palette.ambientGlowPlayingOpacity : palette.ambientGlowIdleOpacity
                ),
                Color.clear
            ],
            center: center,
            startRadius: 20,
            endRadius: max(size.width, size.height) * 0.55
        )
        .ignoresSafeArea()
        .animation(.easeOut(duration: 0.55), value: engine.isPlaying)
    }

    private static func divisionRegions(in geo: GeometryProxy) -> [DivisionRect] {
        if #available(iOS 27.1, *) {
            return geo.reservedRegions(kind: .division, options: .includeInactive).map {
                DivisionRect(rect: $0.frame, isActive: $0.isActive)
            }
        }
        return []
    }
}

private struct PrivacySheetView: View {
    let palette: WarmLightPalette
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("No ads, no tracking, no accounts, and no data collection. White Noise generates all audio locally on your device and makes zero network requests.")
                    Text("Front Camera (Ambient Light Sensor)")
                        .font(.headline)
                        .foregroundStyle(palette.playingStatusText.color)
                    Text("When permitted, White Noise reads front-camera auto-exposure metadata solely in memory to dim the screen and warm the palette in dark rooms. No photos or video are ever saved or transmitted. Metering stops immediately when you lock your phone or switch apps. Denying permission falls back to iOS Auto-Brightness.")
                    Text("Face-Down Blackout")
                        .font(.headline)
                        .foregroundStyle(palette.playingStatusText.color)
                    Text("While playing on screen, device orientation is checked locally solely to turn the screen pure black when placed face-down.")
                    Link("View Online Privacy Policy", destination: URL(string: "https://rohanpandula.github.io/white-noise-ios/privacy.html")!)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(palette.playingStatusText.color)
                        .padding(.top, 4)
                }
                .font(.subheadline)
                .foregroundStyle(palette.headerText.color)
                .padding(24)
            }
            .background(palette.backgroundBase.color.ignoresSafeArea())
            .navigationTitle("Privacy Policy")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .foregroundStyle(palette.playingStatusText.color)
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}
