import CoreGraphics
import XCTest
@testable import WhiteNoise

final class DuoPostureTests: XCTestCase {
    func testStandardAndCoverScreensResolveToSinglePane() {
        // Standard iPhone 18 Pro
        XCTAssertEqual(
            DuoLayoutResolver.resolve(size: CGSize(width: 402, height: 874), hingeStatus: .unavailable, divisionRegions: []),
            .singlePane
        )
        // iPhone Duo closed cover screen
        XCTAssertEqual(
            DuoLayoutResolver.resolve(size: CGSize(width: 466, height: 678), hingeStatus: .closed, divisionRegions: []),
            .singlePane
        )
        // Non-foldable iPad
        XCTAssertEqual(
            DuoLayoutResolver.resolve(size: CGSize(width: 834, height: 1194), hingeStatus: .unavailable, divisionRegions: []),
            .singlePane
        )
    }

    func testActiveHorizontalDivisionResolvesToTabletop() {
        let division = DivisionRect(
            rect: CGRect(x: 0, y: 320, width: 951, height: 28),
            isActive: true
        )
        let mode = DuoLayoutResolver.resolve(
            size: CGSize(width: 951, height: 669),
            hingeStatus: .partiallyOpen,
            divisionRegions: [division]
        )
        XCTAssertEqual(mode, .flexTabletop(splitY: 320, hingeHeight: 28))
    }

    func testActiveVerticalDivisionResolvesToBook() {
        let division = DivisionRect(
            rect: CGRect(x: 322, y: 0, width: 24, height: 951),
            isActive: true
        )
        let mode = DuoLayoutResolver.resolve(
            size: CGSize(width: 669, height: 951),
            hingeStatus: .fullyOpen,
            divisionRegions: [division]
        )
        XCTAssertEqual(mode, .flexBook(splitX: 322, hingeWidth: 24))
    }

    func testOpenHingeWithoutDivisionRegionFallsBackByAspectRatio() {
        // Wide unfolded Duo (951×669) has a vertical crease -> Book mode.
        let wide = DuoLayoutResolver.resolve(
            size: CGSize(width: 951, height: 669),
            hingeStatus: .fullyOpen,
            divisionRegions: []
        )
        XCTAssertEqual(wide, .flexBook(splitX: 465.5, hingeWidth: 20))

        // Tall rotated Duo (669×951) has a horizontal crease -> Tabletop mode.
        let tall = DuoLayoutResolver.resolve(
            size: CGSize(width: 669, height: 951),
            hingeStatus: .partiallyOpen,
            divisionRegions: []
        )
        XCTAssertEqual(tall, .flexTabletop(splitY: 465.5, hingeHeight: 20))
    }

    func testDebugOverrides() {
        let size = CGSize(width: 466, height: 678)
        XCTAssertEqual(
            DuoLayoutResolver.resolve(size: size, hingeStatus: .closed, divisionRegions: [], debugOverride: .cover),
            .singlePane
        )
        XCTAssertEqual(
            DuoLayoutResolver.resolve(size: size, hingeStatus: .closed, divisionRegions: [], debugOverride: .tabletop),
            .flexTabletop(splitY: 327, hingeHeight: 24)
        )
        XCTAssertEqual(
            DuoLayoutResolver.resolve(size: size, hingeStatus: .closed, divisionRegions: [], debugOverride: .book),
            .flexBook(splitX: 221, hingeWidth: 24)
        )
    }
}
