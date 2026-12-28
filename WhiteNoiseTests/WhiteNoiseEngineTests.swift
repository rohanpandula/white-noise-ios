import AVFAudio
import XCTest
@testable import WhiteNoise

@MainActor
private final class MockAudioSession: AudioSessionControlling {
    enum Event: Equatable {
        case activate
        case deactivate
    }

    var events: [Event] = []
    var shouldThrowOnActivate = false

    func activateForPlayback() throws {
        events.append(.activate)
        if shouldThrowOnActivate {
            throw NSError(domain: "test", code: 1)
        }
    }

    func deactivate() {
        events.append(.deactivate)
    }
}

@MainActor
private final class MockAudioOutput: AudioOutputControlling {
    enum Event: Equatable {
        case start
        case stop
        case reset
    }

    var events: [Event] = []
    var isRunning = false
    var shouldThrowOnStart = false
    var engineIdentifier: ObjectIdentifier?

    func start(renderKernel: NoiseRenderKernel) throws {
        events.append(.start)
        if shouldThrowOnStart {
            throw NSError(domain: "test", code: 2)
        }
        isRunning = true
    }

    func stop() {
        events.append(.stop)
        isRunning = false
    }

    func reset() {
        events.append(.reset)
        isRunning = false
    }
}

@MainActor
private final class MockNowPlaying: NowPlayingControlling {
    var updates: [Bool] = []
    var clearCount = 0
    var onPlay: (@MainActor () -> Void)?
    var onPause: (@MainActor () -> Void)?
    var onToggle: (@MainActor () -> Void)?

    func configureRemoteCommands(
        onPlay: @escaping @MainActor () -> Void,
        onPause: @escaping @MainActor () -> Void,
        onToggle: @escaping @MainActor () -> Void
    ) {
        self.onPlay = onPlay
        self.onPause = onPause
        self.onToggle = onToggle
    }

    func update(isPlaying: Bool) {
        updates.append(isPlaying)
    }

    func clear() {
        clearCount += 1
    }
}

@MainActor
final class WhiteNoiseEngineTests: XCTestCase {
    private func makeSUT(fadeOutDuration: Duration = .milliseconds(40)) -> (
        WhiteNoiseEngine,
        MockAudioSession,
        MockAudioOutput,
        MockNowPlaying,
        NoiseRenderKernel
    ) {
        let session = MockAudioSession()
        let output = MockAudioOutput()
        let nowPlaying = MockNowPlaying()
        let kernel = NoiseRenderKernel()
        let engine = WhiteNoiseEngine(
            session: session,
            output: output,
            nowPlaying: nowPlaying,
            renderKernel: kernel,
            fadeOutDuration: fadeOutDuration,
            observeSystemNotifications: false
        )
        return (engine, session, output, nowPlaying, kernel)
    }

    func testPlayActivatesSessionStartsOutputAndUpdatesNowPlaying() {
        let (engine, session, output, nowPlaying, kernel) = makeSUT()

        engine.play()

        XCTAssertTrue(engine.isPlaying)
        XCTAssertNil(engine.errorMessage)
        XCTAssertEqual(session.events, [.activate])
        XCTAssertEqual(output.events, [.start])
        XCTAssertTrue(output.isRunning)
        XCTAssertEqual(kernel.targetGain, 1.0)
        XCTAssertEqual(nowPlaying.updates, [true])
    }

    func testPauseFadesOutThenStopsOutputAndDeactivatesSession() async {
        let (engine, session, output, nowPlaying, kernel) = makeSUT(fadeOutDuration: .milliseconds(30))

        engine.play()
        engine.pause()

        XCTAssertFalse(engine.isPlaying)
        XCTAssertEqual(kernel.targetGain, 0.0)
        XCTAssertEqual(nowPlaying.updates, [true, false])
        // Still running during fade-out.
        XCTAssertTrue(output.isRunning)

        try? await Task.sleep(for: .milliseconds(100))

        XCTAssertFalse(output.isRunning)
        XCTAssertEqual(output.events, [.start, .stop])
        XCTAssertEqual(session.events, [.activate, .deactivate])
    }

    func testRapidPauseThenPlayCancelsPendingShutdown() async {
        let (engine, session, output, _, kernel) = makeSUT(fadeOutDuration: .milliseconds(50))

        engine.play()
        engine.pause()
        engine.play()

        try? await Task.sleep(for: .milliseconds(120))

        XCTAssertTrue(engine.isPlaying)
        XCTAssertTrue(output.isRunning)
        XCTAssertEqual(kernel.targetGain, 1.0)
        XCTAssertEqual(output.events, [.start])
        XCTAssertEqual(session.events, [.activate, .activate])
    }

    func testInterruptionBeganPausesAndEndedWithShouldResumeResumes() {
        let (engine, _, output, nowPlaying, kernel) = makeSUT()

        engine.play()
        engine.handleInterruption(type: .began, options: [])

        XCTAssertFalse(engine.isPlaying)
        XCTAssertFalse(output.isRunning)
        XCTAssertEqual(kernel.targetGain, 0.0)
        XCTAssertEqual(nowPlaying.updates.last, false)

        engine.handleInterruption(type: .ended, options: [.shouldResume])

        XCTAssertTrue(engine.isPlaying)
        XCTAssertTrue(output.isRunning)
        XCTAssertEqual(kernel.targetGain, 1.0)
        XCTAssertEqual(nowPlaying.updates.last, true)
    }

    func testInterruptionEndedWithoutShouldResumeStaysPaused() {
        let (engine, _, output, _, _) = makeSUT()

        engine.play()
        engine.handleInterruption(type: .began, options: [])
        engine.handleInterruption(type: .ended, options: [])

        XCTAssertFalse(engine.isPlaying)
        XCTAssertFalse(output.isRunning)
    }

    func testInterruptionWhenAlreadyPausedDoesNotAutoStart() {
        let (engine, _, output, _, _) = makeSUT()

        engine.handleInterruption(type: .began, options: [])
        engine.handleInterruption(type: .ended, options: [.shouldResume])

        XCTAssertFalse(engine.isPlaying)
        XCTAssertFalse(output.isRunning)
    }

    func testRouteChangeOldDeviceUnavailablePausesActivePlayback() {
        let (engine, _, _, _, kernel) = makeSUT()

        engine.play()
        engine.handleRouteChange(reason: .newDeviceAvailable)
        XCTAssertTrue(engine.isPlaying)

        engine.handleRouteChange(reason: .oldDeviceUnavailable)
        XCTAssertFalse(engine.isPlaying)
        XCTAssertEqual(kernel.targetGain, 0.0)
    }

    func testConfigurationChangeWhilePlayingRebuildsOutput() {
        let (engine, _, output, _, kernel) = makeSUT()

        engine.play()
        engine.handleAudioEngineConfigurationChange()

        XCTAssertTrue(engine.isPlaying)
        XCTAssertTrue(output.isRunning)
        XCTAssertEqual(output.events, [.start, .reset, .start])
        XCTAssertEqual(kernel.targetGain, 1.0)
    }

    func testMediaServicesResetCleansUpState() {
        let (engine, _, output, nowPlaying, kernel) = makeSUT()

        engine.play()
        engine.handleMediaServicesReset()

        XCTAssertFalse(engine.isPlaying)
        XCTAssertFalse(output.isRunning)
        XCTAssertEqual(kernel.targetGain, 0.0)
        XCTAssertEqual(output.events, [.start, .reset])
        XCTAssertEqual(nowPlaying.clearCount, 1)
    }

    func testSessionActivationFailureSetsErrorAndStaysStopped() {
        let (engine, session, output, nowPlaying, kernel) = makeSUT()
        session.shouldThrowOnActivate = true

        engine.play()

        XCTAssertFalse(engine.isPlaying)
        XCTAssertFalse(output.isRunning)
        XCTAssertEqual(kernel.targetGain, 0.0)
        XCTAssertNotNil(engine.errorMessage)
        XCTAssertEqual(nowPlaying.updates.last, false)
    }

    func testRemoteCommandsDriveEngine() {
        let (engine, _, _, nowPlaying, _) = makeSUT()

        nowPlaying.onPlay?()
        XCTAssertTrue(engine.isPlaying)

        nowPlaying.onPause?()
        XCTAssertFalse(engine.isPlaying)

        nowPlaying.onToggle?()
        XCTAssertTrue(engine.isPlaying)

        nowPlaying.onToggle?()
        XCTAssertFalse(engine.isPlaying)
    }

    func testExplicitPauseDuringInterruptionPreventsAutoResume() {
        let (engine, _, output, _, _) = makeSUT()

        engine.play()
        engine.handleInterruption(type: .began, options: [])
        engine.pause()
        engine.handleInterruption(type: .ended, options: [.shouldResume])

        XCTAssertFalse(engine.isPlaying)
        XCTAssertFalse(output.isRunning)
    }

    func testHeadphoneDisconnectDuringInterruptionPreventsAutoResume() {
        let (engine, _, output, _, _) = makeSUT()

        engine.play()
        engine.handleInterruption(type: .began, options: [])
        engine.handleRouteChange(reason: .oldDeviceUnavailable)
        engine.handleInterruption(type: .ended, options: [.shouldResume])

        XCTAssertFalse(engine.isPlaying)
        XCTAssertFalse(output.isRunning)
    }

    func testHeadphoneDisconnectStopsOutputImmediately() {
        let (engine, session, output, nowPlaying, kernel) = makeSUT(fadeOutDuration: .seconds(5))

        engine.play()
        engine.handleRouteChange(reason: .oldDeviceUnavailable)

        XCTAssertFalse(engine.isPlaying)
        XCTAssertFalse(output.isRunning)
        XCTAssertEqual(kernel.targetGain, 0.0)
        XCTAssertEqual(output.events, [.start, .stop])
        XCTAssertEqual(session.events, [.activate, .deactivate])
        XCTAssertEqual(nowPlaying.updates.last, false)
    }

    func testSecondPauseWhileHardwareStoppedDuringFadeCompletesCleanup() {
        let (engine, session, output, _, _) = makeSUT(fadeOutDuration: .seconds(5))

        engine.play()
        engine.pause()
        // Simulate hardware stopping mid-fade before the delayed teardown fires.
        output.isRunning = false
        engine.pause()

        XCTAssertFalse(engine.isPlaying)
        XCTAssertEqual(output.events, [.start, .stop])
        XCTAssertEqual(session.events, [.activate, .deactivate])
    }

    func testStaleConfigurationChangeFromRetiredEngineIsIgnored() {
        let (engine, _, output, _, _) = makeSUT()
        let activeToken = NSObject()
        let retiredToken = NSObject()
        output.engineIdentifier = ObjectIdentifier(activeToken)

        engine.play()
        engine.handleAudioEngineConfigurationChange(senderID: ObjectIdentifier(retiredToken))

        XCTAssertTrue(engine.isPlaying)
        XCTAssertEqual(output.events, [.start])

        engine.handleAudioEngineConfigurationChange(senderID: ObjectIdentifier(activeToken))

        XCTAssertTrue(engine.isPlaying)
        XCTAssertEqual(output.events, [.start, .reset, .start])
    }
}
