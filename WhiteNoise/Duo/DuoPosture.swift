import CoreGraphics
import Foundation

enum HingeStatusSnapshot: Equatable, Sendable {
    case unavailable
    case unknown
    case closed
    case partiallyOpen
    case fullyOpen
}

struct DivisionRect: Equatable, Sendable {
    let rect: CGRect
    let isActive: Bool
}

enum DuoLayoutMode: Equatable, Sendable {
    case singlePane
    case flexTabletop(splitY: CGFloat, hingeHeight: CGFloat)
    case flexBook(splitX: CGFloat, hingeWidth: CGFloat)
}

enum DuoDebugPosture: String, Sendable {
    case cover
    case book
    case tabletop
}

struct DuoLayoutResolver: Sendable {
    static func resolve(
        size: CGSize,
        hingeStatus: HingeStatusSnapshot,
        divisionRegions: [DivisionRect],
        debugOverride: DuoDebugPosture? = nil
    ) -> DuoLayoutMode {
        guard size.width > 0, size.height > 0 else {
            return .singlePane
        }

        if let debugOverride {
            switch debugOverride {
            case .cover:
                return .singlePane
            case .tabletop:
                guard size.height >= 420 else { return .singlePane }
                let hingeHeight: CGFloat = 24
                return .flexTabletop(splitY: size.height * 0.5 - hingeHeight * 0.5, hingeHeight: hingeHeight)
            case .book:
                guard size.width >= 380 else { return .singlePane }
                let hingeWidth: CGFloat = 24
                return .flexBook(splitX: size.width * 0.5 - hingeWidth * 0.5, hingeWidth: hingeWidth)
            }
        }

        let isHingeOpen = (hingeStatus == .partiallyOpen || hingeStatus == .fullyOpen)

        // Prefer active division regions; fall back to inactive ones when the hinge itself is open
        // so the play button never sits across a physical crease.
        let candidateRegion = divisionRegions.first(where: { $0.isActive })
            ?? (isHingeOpen ? divisionRegions.first : nil)

        if let region = candidateRegion {
            let rect = region.rect
            if rect.width >= rect.height {
                let topHeight = rect.minY
                let bottomHeight = size.height - rect.maxY
                if topHeight >= 180 && bottomHeight >= 180 {
                    return .flexTabletop(splitY: topHeight, hingeHeight: max(rect.height, 16))
                }
            } else {
                let leftWidth = rect.minX
                let rightWidth = size.width - rect.maxX
                if leftWidth >= 220 && rightWidth >= 220 {
                    return .flexBook(splitX: leftWidth, hingeWidth: max(rect.width, 16))
                }
            }
        }

        // Hardware hinge fallback when no explicit division region was supplied.
        // Wide unfolded inner display (e.g., 951×669) has a vertical crease → Book mode;
        // tall rotated inner display (e.g., 669×951) has a horizontal crease → Tabletop mode.
        if isHingeOpen {
            if size.width > size.height && size.width >= 560 && size.height >= 480 {
                let hingeWidth: CGFloat = 20
                return .flexBook(splitX: size.width * 0.5 - hingeWidth * 0.5, hingeWidth: hingeWidth)
            }
            if size.height >= size.width && size.height >= 560 {
                let hingeHeight: CGFloat = 20
                return .flexTabletop(splitY: size.height * 0.5 - hingeHeight * 0.5, hingeHeight: hingeHeight)
            }
        }

        return .singlePane
    }
}
