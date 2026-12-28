import Foundation
import UIKit

@MainActor
protocol ScreenBrightnessControlling: AnyObject {
    var currentBrightness: Double { get }
    func setBrightness(_ value: Double)
    func observeBrightnessChanges(_ handler: @escaping @MainActor (Double) -> Void)
    func stopObserving()
}

@MainActor
final class UIScreenBrightnessController: ScreenBrightnessControlling {
    nonisolated(unsafe) private var observer: NSObjectProtocol?

    deinit {
        if let observer {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    private var activeScreen: UIScreen? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        if let foreground = scenes.first(where: { $0.activationState == .foregroundActive }) {
            return foreground.screen
        }
        return scenes.first?.screen
    }

    var currentBrightness: Double {
        Double(activeScreen?.brightness ?? 0.35)
    }

    func setBrightness(_ value: Double) {
        let clamped = min(max(value, 0.0), 1.0)
        activeScreen?.brightness = CGFloat(clamped)
    }

    func observeBrightnessChanges(_ handler: @escaping @MainActor (Double) -> Void) {
        stopObserving()
        observer = NotificationCenter.default.addObserver(
            forName: UIScreen.brightnessDidChangeNotification,
            object: nil,
            queue: nil
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                handler(self.currentBrightness)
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
