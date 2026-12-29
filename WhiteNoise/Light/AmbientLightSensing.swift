@preconcurrency import AVFoundation
import CoreMedia
import Foundation
import ImageIO
import QuartzCore

enum AmbientLightSensorStatus: Equatable, Sendable {
    case idle
    case activeCamera
    case fallbackScreenBrightness
}

@MainActor
protocol AmbientLightSensing: AnyObject {
    func start(
        onLightReading: @escaping @MainActor (Double) -> Void,
        onStatusChange: @escaping @MainActor (AmbientLightSensorStatus) -> Void
    )
    func stop()
    func refreshCameraIfNeeded()
}

extension AmbientLightSensing {
    func refreshCameraIfNeeded() {}
}

@MainActor
final class CameraAmbientLightSensor: AmbientLightSensing {
    private let worker = CaptureWorker()
    private var generation: UInt64 = 0
    private var isActive = false
    private var lastOnLightReading: (@MainActor (Double) -> Void)?
    private var lastOnStatusChange: (@MainActor (AmbientLightSensorStatus) -> Void)?

    func start(
        onLightReading: @escaping @MainActor (Double) -> Void,
        onStatusChange: @escaping @MainActor (AmbientLightSensorStatus) -> Void
    ) {
        generation &+= 1
        let currentGeneration = generation
        isActive = true

        let guardedReading: @MainActor (Double) -> Void = { [weak self] level in
            guard let self, self.isActive, self.generation == currentGeneration else { return }
            onLightReading(level)
        }
        let guardedStatus: @MainActor (AmbientLightSensorStatus) -> Void = { [weak self] status in
            guard let self, self.isActive, self.generation == currentGeneration else { return }
            onStatusChange(status)
        }

        lastOnLightReading = guardedReading
        lastOnStatusChange = guardedStatus

        guard Self.discoverFrontCamera() != nil else {
            guardedStatus(.fallbackScreenBrightness)
            return
        }

        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            startCaptureWorker(onLightReading: guardedReading, onStatusChange: guardedStatus)
        case .notDetermined:
            Task { @MainActor [weak self] in
                let granted = await AVCaptureDevice.requestAccess(for: .video)
                guard let self, self.isActive, self.generation == currentGeneration else { return }
                if granted {
                    self.startCaptureWorker(onLightReading: guardedReading, onStatusChange: guardedStatus)
                } else {
                    guardedStatus(.fallbackScreenBrightness)
                }
            }
        case .denied, .restricted:
            guardedStatus(.fallbackScreenBrightness)
        @unknown default:
            guardedStatus(.fallbackScreenBrightness)
        }
    }

    func stop() {
        generation &+= 1
        isActive = false
        lastOnLightReading = nil
        lastOnStatusChange = nil
        worker.stop()
    }

    func refreshCameraIfNeeded() {
        guard isActive, AVCaptureDevice.authorizationStatus(for: .video) == .authorized else { return }
        guard let onLightReading = lastOnLightReading, let onStatusChange = lastOnStatusChange else { return }
        worker.refreshIfNeeded(onLightReading: onLightReading, onStatusChange: onStatusChange)
    }

    private func startCaptureWorker(
        onLightReading: @escaping @MainActor (Double) -> Void,
        onStatusChange: @escaping @MainActor (AmbientLightSensorStatus) -> Void
    ) {
        worker.start(onLightReading: onLightReading, onStatusChange: onStatusChange)
    }

    // Strictly front camera to match NSCameraUsageDescription disclosure; fall back if unavailable.
    nonisolated private static func discoverFrontCamera() -> AVCaptureDevice? {
        AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front)
    }

    /// Runs all AVFoundation configuration and frame callbacks off the main actor on a utility queue,
    /// avoiding Swift 6 @MainActor executor assertions during real-time sample buffer delivery.
    private final class CaptureWorker: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
        private let queue = DispatchQueue(label: "app.whitenoise.lightsensor", qos: .utility)
        private var session: AVCaptureSession?
        private var activeDevice: AVCaptureDevice?
        private var videoOutput: AVCaptureVideoDataOutput?
        private var sessionObservers: [NSObjectProtocol] = []
        private var lastSampleTimestamp: CFTimeInterval = 0
        private var sessionStartTimestamp: CFTimeInterval = 0
        private var onLightReading: (@MainActor (Double) -> Void)?
        private var onStatusChange: (@MainActor (AmbientLightSensorStatus) -> Void)?
        private let minSampleInterval: CFTimeInterval = 0.40
        private let warmupDuration: CFTimeInterval = 0.60
        private let maxExposureSettleDuration: CFTimeInterval = 1.50

        deinit {
            for observer in sessionObservers {
                NotificationCenter.default.removeObserver(observer)
            }
        }

        func start(
            onLightReading: @escaping @MainActor (Double) -> Void,
            onStatusChange: @escaping @MainActor (AmbientLightSensorStatus) -> Void
        ) {
            queue.async { [weak self] in
                guard let self else { return }
                self.onLightReading = onLightReading
                self.onStatusChange = onStatusChange
                self.configureAndStartLocked()
            }
        }

        func stop() {
            queue.async { [weak self] in
                guard let self else { return }
                self.tearDownLocked()
            }
        }

        func refreshIfNeeded(
            onLightReading: @escaping @MainActor (Double) -> Void,
            onStatusChange: @escaping @MainActor (AmbientLightSensorStatus) -> Void
        ) {
            queue.async { [weak self] in
                guard let self else { return }
                self.onLightReading = onLightReading
                self.onStatusChange = onStatusChange
                guard let currentCamera = CameraAmbientLightSensor.discoverFrontCamera() else {
                    self.tearDownLocked()
                    Task { @MainActor in onStatusChange(.fallbackScreenBrightness) }
                    return
                }
                if self.activeDevice?.uniqueID != currentCamera.uniqueID || self.session?.isRunning != true {
                    self.configureAndStartLocked()
                }
            }
        }

        private func configureAndStartLocked() {
            tearDownLocked()

            guard let device = CameraAmbientLightSensor.discoverFrontCamera() else {
                notifyStatus(.fallbackScreenBrightness)
                return
            }

            let captureSession = AVCaptureSession()
            // Critical: never touch or interrupt White Noise's background AVAudioSession.
            captureSession.usesApplicationAudioSession = false
            captureSession.automaticallyConfiguresApplicationAudioSession = false

            captureSession.beginConfiguration()
            if captureSession.canSetSessionPreset(.low) {
                captureSession.sessionPreset = .low
            }

            guard let input = try? AVCaptureDeviceInput(device: device),
                  captureSession.canAddInput(input) else {
                captureSession.commitConfiguration()
                notifyStatus(.fallbackScreenBrightness)
                return
            }
            captureSession.addInput(input)

            let output = AVCaptureVideoDataOutput()
            output.alwaysDiscardsLateVideoFrames = true
            output.setSampleBufferDelegate(self, queue: queue)
            guard captureSession.canAddOutput(output) else {
                captureSession.commitConfiguration()
                notifyStatus(.fallbackScreenBrightness)
                return
            }
            captureSession.addOutput(output)
            captureSession.commitConfiguration()

            if (try? device.lockForConfiguration()) != nil {
                if device.isExposureModeSupported(.continuousAutoExposure) {
                    device.exposureMode = .continuousAutoExposure
                }
                if let lowRateRange = device.activeFormat.videoSupportedFrameRateRanges.first(where: { $0.minFrameRate <= 4.0 }) {
                    let targetDuration = CMTime(value: 1, timescale: 4)
                    if targetDuration <= lowRateRange.maxFrameDuration && targetDuration >= lowRateRange.minFrameDuration {
                        device.activeVideoMinFrameDuration = targetDuration
                        device.activeVideoMaxFrameDuration = targetDuration
                    }
                }
                device.unlockForConfiguration()
            }

            session = captureSession
            activeDevice = device
            videoOutput = output
            lastSampleTimestamp = 0

            let center = NotificationCenter.default
            sessionObservers.append(
                center.addObserver(
                    forName: AVCaptureSession.wasInterruptedNotification,
                    object: captureSession,
                    queue: nil
                ) { [weak self] _ in
                    self?.queue.async { [weak self] in
                        self?.notifyStatus(.fallbackScreenBrightness)
                    }
                }
            )
            sessionObservers.append(
                center.addObserver(
                    forName: AVCaptureSession.interruptionEndedNotification,
                    object: captureSession,
                    queue: nil
                ) { [weak self] _ in
                    self?.queue.async { [weak self] in
                        guard let self, let session = self.session else { return }
                        if !session.isRunning {
                            self.sessionStartTimestamp = CACurrentMediaTime()
                            session.startRunning()
                        }
                        self.notifyStatus(session.isRunning ? .activeCamera : .fallbackScreenBrightness)
                    }
                }
            )
            sessionObservers.append(
                center.addObserver(
                    forName: AVCaptureSession.runtimeErrorNotification,
                    object: captureSession,
                    queue: nil
                ) { [weak self] _ in
                    self?.queue.async { [weak self] in
                        self?.notifyStatus(.fallbackScreenBrightness)
                    }
                }
            )

            sessionStartTimestamp = CACurrentMediaTime()
            captureSession.startRunning()
            notifyStatus(captureSession.isRunning ? .activeCamera : .fallbackScreenBrightness)
        }

        private func tearDownLocked() {
            for observer in sessionObservers {
                NotificationCenter.default.removeObserver(observer)
            }
            sessionObservers.removeAll()
            videoOutput?.setSampleBufferDelegate(nil, queue: nil)
            if let captureSession = session {
                if captureSession.isRunning {
                    captureSession.stopRunning()
                }
                for input in captureSession.inputs {
                    captureSession.removeInput(input)
                }
                for output in captureSession.outputs {
                    captureSession.removeOutput(output)
                }
            }
            videoOutput = nil
            activeDevice = nil
            session = nil
            lastSampleTimestamp = 0
            sessionStartTimestamp = 0
        }

        private func notifyStatus(_ status: AmbientLightSensorStatus) {
            guard let callback = onStatusChange else { return }
            Task { @MainActor in
                callback(status)
            }
        }

        func captureOutput(
            _ output: AVCaptureOutput,
            didOutput sampleBuffer: CMSampleBuffer,
            from connection: AVCaptureConnection
        ) {
            let now = CACurrentMediaTime()
            let elapsed = now - sessionStartTimestamp
            // Skip unconverged startup frames so initial auto-exposure never causes a bright spike.
            if elapsed < warmupDuration {
                return
            }
            if let device = activeDevice, device.isAdjustingExposure, elapsed < maxExposureSettleDuration {
                return
            }
            guard now - lastSampleTimestamp >= minSampleInterval else { return }
            lastSampleTimestamp = now

            let level: Double
            if let device = activeDevice,
               let ev = AmbientLightMath.exposureValue(
                   lensAperture: device.lensAperture,
                   exposureDurationSeconds: CMTimeGetSeconds(device.exposureDuration),
                   iso: device.iso,
                   exposureTargetOffset: device.exposureTargetOffset
               ) {
                level = AmbientLightMath.normalizedLightLevel(fromEV: ev)
            } else if let exifDict = CMGetAttachment(
                sampleBuffer,
                key: kCGImagePropertyExifDictionary,
                attachmentModeOut: nil
            ) as? [CFString: Any],
                      let bv = exifDict[kCGImagePropertyExifBrightnessValue] as? NSNumber {
                level = AmbientLightMath.normalizedLightLevel(fromExifBrightnessValue: bv.doubleValue)
            } else {
                return
            }

            guard let callback = onLightReading else { return }
            Task { @MainActor in
                callback(level)
            }
        }
    }
}
