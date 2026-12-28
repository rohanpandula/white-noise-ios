import XCTest
@testable import WhiteNoise

final class WarmLightPaletteTests: XCTestCase {
    func testExposureValueCalculationAndInvalidInputs() {
        // Sunny f/2, 1/1000s, ISO 100 -> EV ~= 11.97
        let brightEV = AmbientLightMath.exposureValue(
            lensAperture: 2.0,
            exposureDurationSeconds: 0.001,
            iso: 100
        )
        XCTAssertNotNil(brightEV)
        XCTAssertEqual(brightEV ?? 0, 11.9658, accuracy: 0.01)

        // Dim room f/1.8, 1/15s, ISO 1600 -> EV ~= 1.60
        let dimEV = AmbientLightMath.exposureValue(
            lensAperture: 1.8,
            exposureDurationSeconds: 1.0 / 15.0,
            iso: 1600
        )
        XCTAssertNotNil(dimEV)
        XCTAssertEqual(dimEV ?? 0, 1.60, accuracy: 0.05)

        // Pitch dark with negative exposureTargetOffset pushes EV lower
        let darkEV = AmbientLightMath.exposureValue(
            lensAperture: 1.8,
            exposureDurationSeconds: 1.0 / 4.0,
            iso: 3200,
            exposureTargetOffset: -2.0
        )
        XCTAssertNotNil(darkEV)
        XCTAssertLessThan(darkEV ?? 0, 0.0)

        // Invalid inputs return nil
        XCTAssertNil(AmbientLightMath.exposureValue(lensAperture: 0, exposureDurationSeconds: 0.01, iso: 100))
        XCTAssertNil(AmbientLightMath.exposureValue(lensAperture: 1.8, exposureDurationSeconds: -1, iso: 100))
        XCTAssertNil(AmbientLightMath.exposureValue(lensAperture: 1.8, exposureDurationSeconds: 0.01, iso: .nan))
        XCTAssertNil(AmbientLightMath.exposureValue(lensAperture: 1.8, exposureDurationSeconds: 0.01, iso: 100, exposureTargetOffset: .infinity))
    }

    func testNormalizationAndBrightnessCurveBounds() {
        XCTAssertEqual(AmbientLightMath.normalizedLightLevel(fromEV: -10), 0.0)
        XCTAssertEqual(AmbientLightMath.normalizedLightLevel(fromEV: -2.0), 0.0)
        XCTAssertEqual(AmbientLightMath.normalizedLightLevel(fromEV: 4.0), 0.5, accuracy: 0.001)
        XCTAssertEqual(AmbientLightMath.normalizedLightLevel(fromEV: 10.0), 1.0)
        XCTAssertEqual(AmbientLightMath.normalizedLightLevel(fromEV: 20.0), 1.0)
        XCTAssertEqual(AmbientLightMath.normalizedLightLevel(fromEV: .nan), 0.0)

        XCTAssertEqual(AmbientLightMath.normalizedLightLevel(fromExifBrightnessValue: -10), 0.0)
        XCTAssertEqual(AmbientLightMath.normalizedLightLevel(fromExifBrightnessValue: 2.0), 0.5, accuracy: 0.001)
        XCTAssertEqual(AmbientLightMath.normalizedLightLevel(fromExifBrightnessValue: 12), 1.0)

        let low = AmbientLightMath.targetScreenBrightness(forLightLevel: 0.0)
        let mid = AmbientLightMath.targetScreenBrightness(forLightLevel: 0.5)
        let high = AmbientLightMath.targetScreenBrightness(forLightLevel: 1.0)
        XCTAssertEqual(low, 0.05, accuracy: 0.0001)
        XCTAssertEqual(high, 0.85, accuracy: 0.0001)
        XCTAssertLessThan(low, mid)
        XCTAssertLessThan(mid, high)
    }

    func testEMASmoothing() {
        let next = AmbientLightMath.smoothed(current: 0.0, sample: 1.0, alpha: 0.25)
        XCTAssertEqual(next, 0.25, accuracy: 0.0001)
        XCTAssertEqual(AmbientLightMath.smoothed(current: 0.5, sample: 2.0, alpha: 1.0), 1.0)
        XCTAssertEqual(AmbientLightMath.smoothed(current: 0.5, sample: -1.0, alpha: 1.0), 0.0)
    }

    func testBlueLightSuppressionAcrossAllLightLevels() {
        for level in [0.0, 0.25, 0.5, 0.75, 1.0] {
            let p = WarmLightPalette(lightLevel: level)
            let warmTokens: [RGBColor] = [
                p.backgroundBase,
                p.ambientGlow,
                p.buttonPausedRim,
                p.buttonPlayingRim,
                p.glyph,
                p.headerText,
                p.idleStatusText,
                p.playingStatusText,
                p.clockText,
                p.errorText
            ]
            for color in warmTokens {
                XCTAssertLessThan(color.b, color.g, "Blue must stay below green at level \(level)")
                XCTAssertLessThan(color.g, color.r, "Green must stay below red at level \(level)")
            }
        }

        let dark = WarmLightPalette(lightLevel: 0.0)
        XCTAssertLessThanOrEqual(dark.glyph.b, 0.16)
        XCTAssertLessThanOrEqual(dark.headerText.b, 0.16)
        XCTAssertLessThanOrEqual(dark.clockText.b, 0.16)
        XCTAssertLessThanOrEqual(dark.backgroundBase.b, 0.02)
    }

    func testWCAGAAContrastAcrossAllLightLevels() {
        for level in [0.0, 0.25, 0.5, 0.75, 1.0] {
            let p = WarmLightPalette(lightLevel: level)
            XCTAssertGreaterThanOrEqual(
                p.headerText.contrastRatio(against: p.backgroundBase),
                4.5,
                "headerText contrast failed at level \(level)"
            )
            XCTAssertGreaterThanOrEqual(
                p.idleStatusText.contrastRatio(against: p.backgroundBase),
                4.5,
                "idleStatusText contrast failed at level \(level)"
            )
            XCTAssertGreaterThanOrEqual(
                p.playingStatusText.contrastRatio(against: p.backgroundBase),
                4.5,
                "playingStatusText contrast failed at level \(level)"
            )
            XCTAssertGreaterThanOrEqual(
                p.clockText.contrastRatio(against: p.backgroundBase),
                4.5,
                "clockText contrast failed at level \(level)"
            )
            XCTAssertGreaterThanOrEqual(
                p.errorText.contrastRatio(against: p.backgroundBase),
                4.5,
                "errorText contrast failed at level \(level)"
            )
            XCTAssertGreaterThanOrEqual(
                p.glyph.contrastRatio(against: p.buttonPausedTop),
                4.5,
                "glyph vs paused surface contrast failed at level \(level)"
            )
            XCTAssertGreaterThanOrEqual(
                p.glyph.contrastRatio(against: p.buttonPlayingTop),
                4.5,
                "glyph vs playing surface contrast failed at level \(level)"
            )
        }
    }
}
