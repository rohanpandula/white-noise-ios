import Foundation
import Observation
import SwiftUI
import UIKit

@MainActor
@Observable
final class DuoHingeMonitor {
    private(set) var status: HingeStatusSnapshot = .unavailable
    private(set) var angleRadians: CGFloat? = nil
    #if DEBUG
    var debugPosture: DuoDebugPosture? = nil
    #endif

    func update(status: HingeStatusSnapshot, angleRadians: CGFloat?) {
        self.status = status
        self.angleRadians = angleRadians
    }
}

struct HingeObserverView: UIViewRepresentable {
    let monitor: DuoHingeMonitor

    func makeUIView(context: Context) -> HingeObserverUIView {
        let view = HingeObserverUIView()
        view.isUserInteractionEnabled = false
        view.backgroundColor = .clear
        view.installHingeInteraction(monitor: monitor)
        return view
    }

    func updateUIView(_ uiView: HingeObserverUIView, context: Context) {
        uiView.updateMonitor(monitor)
    }

    @MainActor
    final class HingeObserverUIView: UIView {
        private weak var monitor: DuoHingeMonitor?
        private var installedInteraction: (any UIInteraction)?

        func updateMonitor(_ monitor: DuoHingeMonitor) {
            self.monitor = monitor
        }

        func installHingeInteraction(monitor: DuoHingeMonitor) {
            self.monitor = monitor
            guard installedInteraction == nil else { return }

            if #available(iOS 27.1, *) {
                let interaction = UIHingeInteraction { [weak self] _, update in
                    guard let self, let monitor = self.monitor else { return }
                    guard let hinge = update.hinge else {
                        monitor.update(status: .unavailable, angleRadians: nil)
                        return
                    }
                    let mapped: HingeStatusSnapshot
                    switch hinge.status {
                    case .unknown:
                        mapped = .unknown
                    case .closed:
                        mapped = .closed
                    case .partiallyOpen:
                        mapped = .partiallyOpen
                    case .fullyOpen:
                        mapped = .fullyOpen
                    @unknown default:
                        mapped = .unknown
                    }
                    monitor.update(status: mapped, angleRadians: hinge.angle)
                }
                addInteraction(interaction)
                installedInteraction = interaction
            }
        }
    }
}
