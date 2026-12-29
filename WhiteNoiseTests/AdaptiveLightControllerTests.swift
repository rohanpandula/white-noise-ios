import XCTest
@testable import WhiteNoise

@MainActor
private final class MockLightSensor: AmbientLightSensing {
    var startCount = 0
    var stopCount = 0
    var refreshCount = 0
    var onLightReading: (@MainActor (Double) -> Void)?
    var onStatusChange: (@MainActor (AmbientLightSensorStatus) -> Void)?

    func start(
        onLightReading: @escaping @MainActor (Double) -> Void,
        onStatusChange: @escaping @MainActor (AmbientLightSensorStatus) -> Void
    ) {
        startCount += 1
        self.onLightReading = onLightReading
        self.onStatusChange = onStatusChange
    }

    func stop() {
        stopCount += 1
        onLightReading = nil
        onStatusChange = nil
    }

    func refreshCameraIfNeeded() {
        refreshCount += 1
    }
}

@MainActor
private final class MockBrightnessController: ScreenBrightnessControlling {
    var currentBrightness: Double
    var writes: [Double] = []
    var onChange: (@MainActor (Double) -> Void)?

    init(initial: Double = 0.6) {
        self.currentBrightness = initial
    }

    func setBrightness(_ value: Double) {
        currentBrightness = value
        writes.append(value)
        onChange?(value)
    }

    func observeBrightnessChanges(_ handler: @escaping @MainActor (Double) -> Void) {
        onChange = handler
    }

    func stopObserving() {
        onChange = nil
    }

    func simulateUserDrag(to value: Double) {
        currentBrightness = value
        onChange?(value)
    }
}

@MainActor
private final class MockFaceDownMonitor: FaceDownMonitoring {
    var isEnabled = false
    var isFaceDown = false
    var onChange: (@MainActor (Bool) -> Void)?

    func observeChanges(_ handler: @escaping @MainActor (Bool) -> Void) {
        onChange = handler
    }

    func stopObserving() {
        onChange = nil
    }

    func simulateFaceDown(_ faceDown: Bool) {
        isFaceDown = faceDown
        onChange?(faceDown)
    }
}

@MainActor
final class AdaptiveLightControllerTests: XCTestCase {
    func testCameraActiveSmoothsDrivesAndRestoresBrightnessOnBackground() {
        let sensor = MockLightSensor()
        let brightness = MockBrightnessController(initial: 0.72)
        let controller = AdaptiveLightController(sensor: sensor, brightnessController: brightness)

        controller.handleScenePhase(.active)
        XCTAssertEqual(sensor.startCount, 1)

        sensor.onStatusChange?(.activeCamera)
        XCTAssertEqual(controller.sensorStatus, .activeCamera)

        sensor.onLightReading?(0.0)
        // First reading uses alpha 0.55: 0.72 + 0.55 * (0.0 - 0.72) = 0.324
        XCTAssertEqual(controller.lightLevel, 0.324, accuracy: 0.001)
        XCTAssertEqual(brightness.writes.count, 1)
        XCTAssertLessThan(brightness.currentBrightness, 0.72)

        let secondExpected = AmbientLightMath.smoothed(current: controller.lightLevel, sample: 0.0, alpha: 0.20)
        sensor.onLightReading?(0.0)
        XCTAssertEqual(controller.lightLevel, secondExpected, accuracy: 0.001)
        XCTAssertEqual(brightness.writes.count, 2)

        controller.handleScenePhase(.background)
        XCTAssertEqual(sensor.stopCount, 1)
        XCTAssertEqual(brightness.currentBrightness, 0.72, accuracy: 0.0001)
    }

    func testManualBrightnessOverrideStopsWritesAndPreservesUserLevel() {
        let sensor = MockLightSensor()
        let brightness = MockBrightnessController(initial: 0.50)
        let controller = AdaptiveLightController(sensor: sensor, brightnessController: brightness)

        controller.handleScenePhase(.active)
        sensor.onStatusChange?(.activeCamera)
        sensor.onLightReading?(0.1)
        let writesBeforeOverride = brightness.writes.count
        XCTAssertGreaterThan(writesBeforeOverride, 0)

        brightness.simulateUserDrag(to: 0.88)
        sensor.onLightReading?(0.0)
        XCTAssertEqual(brightness.writes.count, writesBeforeOverride, "Must not overwrite after manual drag")

        controller.handleScenePhase(.background)
        XCTAssertEqual(brightness.currentBrightness, 0.88, accuracy: 0.0001)
    }

    func testFallbackModeTracksSystemBrightnessWithoutWriteFeedbackLoop() {
        let sensor = MockLightSensor()
        let brightness = MockBrightnessController(initial: 0.65)
        let controller = AdaptiveLightController(sensor: sensor, brightnessController: brightness)

        controller.handleScenePhase(.active)
        sensor.onStatusChange?(.fallbackScreenBrightness)
        XCTAssertEqual(controller.sensorStatus, .fallbackScreenBrightness)

        brightness.simulateUserDrag(to: 0.15)
        XCTAssertLessThan(controller.lightLevel, 0.65)
        XCTAssertTrue(brightness.writes.isEmpty, "Fallback mode must never write brightness back")

        controller.handleScenePhase(.background)
        XCTAssertTrue(brightness.writes.isEmpty)
    }

    func testDisplayTransitionRefreshesCameraWhenActive() {
        let sensor = MockLightSensor()
        let brightness = MockBrightnessController(initial: 0.5)
        let controller = AdaptiveLightController(sensor: sensor, brightnessController: brightness)

        controller.handleDisplayTransition()
        XCTAssertEqual(sensor.refreshCount, 0)

        controller.handleScenePhase(.active)
        controller.handleDisplayTransition()
        XCTAssertEqual(sensor.refreshCount, 1)
    }

    func testControlCenterInactiveTransitionPreservesManualOverride() {
        let sensor = MockLightSensor()
        let brightness = MockBrightnessController(initial: 0.50)
        let controller = AdaptiveLightController(sensor: sensor, brightnessController: brightness)

        controller.handleScenePhase(.active)
        sensor.onStatusChange?(.activeCamera)
        sensor.onLightReading?(0.1)
        let writesBefore = brightness.writes.count

        // Opening Control Center triggers .inactive, user drags slider, then returns to .active.
        controller.handleScenePhase(.inactive)
        brightness.simulateUserDrag(to: 0.88)
        controller.handleScenePhase(.active)

        sensor.onLightReading?(0.0)
        XCTAssertEqual(brightness.writes.count, writesBefore, "Manual override during .inactive must persist")
        XCTAssertEqual(brightness.currentBrightness, 0.88, accuracy: 0.0001)

        controller.handleScenePhase(.background)
        XCTAssertEqual(brightness.currentBrightness, 0.88, accuracy: 0.0001)
    }

    func testCameraFallbackRestoresAndRelinquishesBrightnessOwnership() {
        let sensor = MockLightSensor()
        let brightness = MockBrightnessController(initial: 0.70)
        let controller = AdaptiveLightController(sensor: sensor, brightnessController: brightness)

        controller.handleScenePhase(.active)
        sensor.onStatusChange?(.activeCamera)
        sensor.onLightReading?(0.0)
        XCTAssertLessThan(brightness.currentBrightness, 0.70)

        sensor.onStatusChange?(.fallbackScreenBrightness)
        XCTAssertEqual(brightness.currentBrightness, 0.70, accuracy: 0.0001)

        brightness.simulateUserDrag(to: 0.90)
        let writesAfterDrag = brightness.writes.count
        controller.handleScenePhase(.background)
        XCTAssertEqual(brightness.writes.count, writesAfterDrag, "Fallback exit must not overwrite user brightness")
        XCTAssertEqual(brightness.currentBrightness, 0.90, accuracy: 0.0001)
    }

    func testOpeningAtLowBrightnessNeverBrightensScreen() {
        let sensor = MockLightSensor()
        let brightness = MockBrightnessController(initial: 0.05)
        let controller = AdaptiveLightController(sensor: sensor, brightnessController: brightness)

        controller.handleScenePhase(.active)
        sensor.onStatusChange?(.activeCamera)

        sensor.onLightReading?(0.8)
        sensor.onLightReading?(1.0)

        XCTAssertTrue(brightness.writes.isEmpty, "Adaptive dimming must never raise brightness above starting level")
        XCTAssertEqual(brightness.currentBrightness, 0.05, accuracy: 0.0001)
        XCTAssertGreaterThan(controller.lightLevel, 0.05, "Palette should still warm/brighten with room light")
    }

    func testDimOnlyCeilingDimsFurtherWhenDarkAndNeverExceedsInitial() {
        let sensor = MockLightSensor()
        let brightness = MockBrightnessController(initial: 0.08)
        let controller = AdaptiveLightController(sensor: sensor, brightnessController: brightness)

        controller.handleScenePhase(.active)
        sensor.onStatusChange?(.activeCamera)

        for _ in 0..<5 {
            sensor.onLightReading?(0.0)
        }
        XCTAssertFalse(brightness.writes.isEmpty)
        XCTAssertLessThan(brightness.currentBrightness, 0.08)

        for _ in 0..<5 {
            sensor.onLightReading?(1.0)
        }
        for written in brightness.writes {
            XCTAssertLessThanOrEqual(written, 0.08 + 0.0001, "Brightness must stay capped at starting ceiling")
        }

        controller.handleScenePhase(.background)
        XCTAssertEqual(brightness.currentBrightness, 0.08, accuracy: 0.0001)
    }

    func testManualDragBeforeFirstDimmingWriteMarksOverride() {
        let sensor = MockLightSensor()
        let brightness = MockBrightnessController(initial: 0.08)
        let controller = AdaptiveLightController(sensor: sensor, brightnessController: brightness)

        controller.handleScenePhase(.active)
        sensor.onStatusChange?(.activeCamera)

        sensor.onLightReading?(0.8)
        XCTAssertTrue(brightness.writes.isEmpty)

        brightness.simulateUserDrag(to: 0.50)
        sensor.onLightReading?(0.0)
        XCTAssertTrue(brightness.writes.isEmpty, "Manual drag before first write must still override auto-dimming")

        controller.handleScenePhase(.background)
        XCTAssertEqual(brightness.currentBrightness, 0.50, accuracy: 0.0001)
    }

    func testFaceDownBlackoutOnlyActiveWhenPlayingInForeground() {
        let monitor = MockFaceDownMonitor()
        let blackout = FaceDownBlackoutController(monitor: monitor)

        blackout.update(isPlaying: false, isForegroundActive: true)
        XCTAssertFalse(monitor.isEnabled)
        XCTAssertFalse(blackout.isBlackedOut)

        blackout.update(isPlaying: true, isForegroundActive: false)
        XCTAssertFalse(monitor.isEnabled)
        XCTAssertFalse(blackout.isBlackedOut)

        blackout.update(isPlaying: true, isForegroundActive: true)
        XCTAssertTrue(monitor.isEnabled)
        XCTAssertFalse(blackout.isBlackedOut)

        monitor.simulateFaceDown(true)
        XCTAssertTrue(blackout.isBlackedOut)

        monitor.simulateFaceDown(false)
        XCTAssertFalse(blackout.isBlackedOut)

        monitor.simulateFaceDown(true)
        XCTAssertTrue(blackout.isBlackedOut)

        // Pausing immediately clears blackout and disables sensor.
        blackout.update(isPlaying: false, isForegroundActive: true)
        XCTAssertFalse(monitor.isEnabled)
        XCTAssertFalse(blackout.isBlackedOut)
    }
}
