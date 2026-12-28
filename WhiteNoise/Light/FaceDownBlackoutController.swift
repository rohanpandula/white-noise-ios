import Foundation
import Observation
import UIKit

@MainActor
protocol FaceDownMonitoring: AnyObject {
    var isEnabled: Bool { get set }
    var isFaceDown: Bool { get }
    func observeChanges(_ handler: @escaping @MainActor (Bool) -> Void)
    func stopObserving()
}

@MainActor
final class UIDeviceFaceDownMonitor: FaceDownMonitoring {
    nonisolated(unsafe) private var observers: [NSObjectProtocol] = []
    private var monitoring = false

    deinit {
        for observer in observers {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    var isEnabled: Bool {
        get { monitoring }
        set {
            guard newValue != monitoring else { return }
            monitoring = newValue
            if newValue {
                UIDevice.current.beginGeneratingDeviceOrientationNotifications()
            } else {
                UIDevice.current.endGeneratingDeviceOrientationNotifications()
            }
        }
    }

    var isFaceDown: Bool {
        UIDevice.current.orientation == .faceDown
    }

    func observeChanges(_ handler: @escaping @MainActor (Bool) -> Void) {
        stopObserving()
        observers.append(
            NotificationCenter.default.addObserver(
                forName: UIDevice.orientationDidChangeNotification,
                object: nil,
                queue: nil
            ) { [weak self] _ in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    handler(self.isFaceDown)
                }
            }
        )
    }

    func stopObserving() {
        for observer in observers {
            NotificationCenter.default.removeObserver(observer)
        }
        observers.removeAll()
    }
}

@MainActor
@Observable
final class FaceDownBlackoutController {
    private(set) var isBlackedOut = false

    @ObservationIgnored private let monitor: FaceDownMonitoring
    @ObservationIgnored private var isDebugPinned = false

    init(monitor: FaceDownMonitoring? = nil) {
        self.monitor = monitor ?? UIDeviceFaceDownMonitor()
    }

    func update(isPlaying: Bool, isForegroundActive: Bool) {
        guard !isDebugPinned else { return }

        if isPlaying && isForegroundActive {
            if !monitor.isEnabled {
                monitor.isEnabled = true
                monitor.observeChanges { [weak self] faceDown in
                    guard let self, !self.isDebugPinned else { return }
                    self.isBlackedOut = faceDown
                }
            }
            isBlackedOut = monitor.isFaceDown
        } else {
            monitor.stopObserving()
            if monitor.isEnabled {
                monitor.isEnabled = false
            }
            isBlackedOut = false
        }
    }

    #if DEBUG
    func setDebugBlackout(_ enabled: Bool) {
        isDebugPinned = true
        monitor.stopObserving()
        if monitor.isEnabled {
            monitor.isEnabled = false
        }
        isBlackedOut = enabled
    }
    #endif
}
