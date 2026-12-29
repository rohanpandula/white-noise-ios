import Foundation
import Observation
import SwiftUI

@MainActor
@Observable
final class AdaptiveLightController {
    private(set) var lightLevel: Double = 0.15
    private(set) var sensorStatus: AmbientLightSensorStatus = .idle

    var palette: WarmLightPalette {
        WarmLightPalette(lightLevel: lightLevel)
    }

    @ObservationIgnored private let sensor: AmbientLightSensing
    @ObservationIgnored private let brightnessController: ScreenBrightnessControlling
    @ObservationIgnored private var isRunning = false
    @ObservationIgnored private var hasReceivedReading = false
    @ObservationIgnored private var savedSystemBrightness: Double?
    @ObservationIgnored private var lastProgrammaticBrightness: Double?
    @ObservationIgnored private var userOverrodeBrightness = false
    @ObservationIgnored private var isDebugPinned = false

    init(
        sensor: AmbientLightSensing? = nil,
        brightnessController: ScreenBrightnessControlling? = nil
    ) {
        self.sensor = sensor ?? CameraAmbientLightSensor()
        self.brightnessController = brightnessController ?? UIScreenBrightnessController()
    }

    func handleScenePhase(_ phase: ScenePhase) {
        switch phase {
        case .active:
            start()
        case .inactive:
            // Keep brightness observation alive across temporary .inactive transitions
            // (such as pulling down Control Center to drag the brightness slider).
            break
        case .background:
            stop()
        @unknown default:
            stop()
        }
    }

    func start() {
        guard !isDebugPinned, !isRunning else { return }
        isRunning = true
        hasReceivedReading = false
        userOverrodeBrightness = false
        lastProgrammaticBrightness = nil

        let initialBrightness = min(max(brightnessController.currentBrightness, 0.0), 1.0)
        savedSystemBrightness = initialBrightness
        lightLevel = initialBrightness

        brightnessController.observeBrightnessChanges { [weak self] newBrightness in
            self?.handleSystemBrightnessChanged(newBrightness)
        }

        sensor.start(
            onLightReading: { [weak self] sample in
                self?.handleCameraLightReading(sample)
            },
            onStatusChange: { [weak self] status in
                self?.handleSensorStatusChange(status)
            }
        )
    }

    func stop() {
        guard isRunning else { return }
        isRunning = false
        sensor.stop()
        brightnessController.stopObserving()

        // Only restore if this controller actually adjusted brightness and the user did not override it.
        if !userOverrodeBrightness,
           lastProgrammaticBrightness != nil,
           let saved = savedSystemBrightness {
            brightnessController.setBrightness(saved)
        }

        lastProgrammaticBrightness = nil
        savedSystemBrightness = nil
        sensorStatus = .idle
    }

    func handleDisplayTransition() {
        guard isRunning, !isDebugPinned else { return }
        sensor.refreshCameraIfNeeded()
    }

    #if DEBUG
    func setDebugLightLevel(_ level: Double) {
        isDebugPinned = true
        if isRunning {
            isRunning = false
            sensor.stop()
            brightnessController.stopObserving()
        }
        lightLevel = min(max(level, 0.0), 1.0)
    }
    #endif

    private func handleSensorStatusChange(_ status: AmbientLightSensorStatus) {
        guard isRunning, !isDebugPinned else { return }
        sensorStatus = status
        if status == .fallbackScreenBrightness {
            // Relinquish programmatic brightness ownership when leaving active camera mode
            // so the display is not stranded dim and future user drags aren't overwritten.
            if !userOverrodeBrightness,
               lastProgrammaticBrightness != nil,
               let saved = savedSystemBrightness {
                brightnessController.setBrightness(saved)
            }
            lastProgrammaticBrightness = nil
            lightLevel = min(max(brightnessController.currentBrightness, 0.0), 1.0)
        }
    }

    private func handleCameraLightReading(_ sample: Double) {
        guard isRunning, !isDebugPinned else { return }
        let alpha = hasReceivedReading ? 0.20 : 0.55
        hasReceivedReading = true
        lightLevel = AmbientLightMath.smoothed(current: lightLevel, sample: sample, alpha: alpha)

        if sensorStatus == .activeCamera && !userOverrodeBrightness {
            let ceiling = savedSystemBrightness ?? 1.0
            let rawTarget = AmbientLightMath.targetScreenBrightness(forLightLevel: lightLevel)
            let target = min(ceiling, rawTarget)

            // Never brighten above the user's starting brightness or churn at the ceiling before dimming.
            if lastProgrammaticBrightness == nil && target >= ceiling - 0.005 {
                return
            }

            // Record before writing so synchronous brightnessDidChange notifications don't trigger override.
            lastProgrammaticBrightness = target
            brightnessController.setBrightness(target)
        }
    }

    private func handleSystemBrightnessChanged(_ newBrightness: Double) {
        guard isRunning, !isDebugPinned else { return }
        let clamped = min(max(newBrightness, 0.0), 1.0)

        switch sensorStatus {
        case .fallbackScreenBrightness, .idle:
            // Follow iOS Auto-Brightness without ever calling setBrightness (avoids feedback loop).
            lightLevel = AmbientLightMath.smoothed(current: lightLevel, sample: clamped, alpha: 0.35)
        case .activeCamera:
            if let reference = lastProgrammaticBrightness ?? savedSystemBrightness,
               abs(clamped - reference) > 0.05 {
                userOverrodeBrightness = true
                savedSystemBrightness = clamped
            }
        }
    }
}
