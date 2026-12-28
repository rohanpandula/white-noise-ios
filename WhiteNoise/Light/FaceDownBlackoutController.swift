import Foundation
import Observation
import UIKit

@MainActor
protocol ProximityMonitoring: AnyObject {
    var isEnabled: Bool { get set }
    var isNear: Bool { get }
    func observeProximityChanges(_ handler: @escaping @MainActor (Bool) -> Void)
    func stopObserving()
}

@MainActor
final class UIDeviceProximityMonitor: ProximityMonitoring {
    nonisolated(unsafe) private var observer: NSObjectProtocol?

    deinit {
        if let observer {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    var isEnabled: Bool {
        get { UIDevice.current.isProximityMonitoringEnabled }
        set { UIDevice.current.isProximityMonitoringEnabled = newValue }
    }

    var isNear: Bool {
        UIDevice.current.proximityState
    }

    func observeProximityChanges(_ handler: @escaping @MainActor (Bool) -> Void) {
        stopObserving()
        observer = NotificationCenter.default.addObserver(
            forName: UIDevice.proximityStateDidChangeNotification,
            object: nil,
            queue: nil
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                handler(self.isNear)
            }
        }
    }

    func stopObserving() {
        if let observer {
            NotificationCenter.default.removeObserver(observer)
            self.observer = nil
        }
    }
}

@MainActor
@Observable
final class FaceDownBlackoutController {
    private(set) var isBlackedOut = false

    @ObservationIgnored private let monitor: ProximityMonitoring
    @ObservationIgnored private var isDebugPinned = false

    init(monitor: ProximityMonitoring? = nil) {
        self.monitor = monitor ?? UIDeviceProximityMonitor()
    }

    func update(isPlaying: Bool, isForegroundActive: Bool) {
        guard !isDebugPinned else { return }

        if isPlaying && isForegroundActive {
            if !monitor.isEnabled {
                monitor.isEnabled = true
                monitor.observeProximityChanges { [weak self] near in
                    guard let self, !self.isDebugPinned else { return }
                    self.isBlackedOut = near
                }
            }
            isBlackedOut = monitor.isNear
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
