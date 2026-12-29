import Foundation
import SwiftUI

struct RGBColor: Equatable, Sendable {
    let r: Double
    let g: Double
    let b: Double
    let a: Double

    init(_ r: Double, _ g: Double, _ b: Double, a: Double = 1.0) {
        self.r = r
        self.g = g
        self.b = b
        self.a = a
    }

    var color: Color {
        Color(.sRGB, red: r, green: g, blue: b, opacity: a)
    }

    static func lerp(_ start: RGBColor, _ end: RGBColor, t: Double) -> RGBColor {
        let clamped = min(max(t, 0.0), 1.0)
        return RGBColor(
            start.r + (end.r - start.r) * clamped,
            start.g + (end.g - start.g) * clamped,
            start.b + (end.b - start.b) * clamped,
            a: start.a + (end.a - start.a) * clamped
        )
    }

    /// Standard WCAG 2.1 sRGB relative luminance.
    var relativeLuminance: Double {
        func linearize(_ channel: Double) -> Double {
            let c = min(max(channel, 0.0), 1.0)
            return c <= 0.04045 ? (c / 12.92) : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linearize(r) + 0.7152 * linearize(g) + 0.0722 * linearize(b)
    }

    /// Standard WCAG 2.1 contrast ratio against an opaque background color.
    func contrastRatio(against background: RGBColor) -> Double {
        let l1 = relativeLuminance
        let l2 = background.relativeLuminance
        let lighter = max(l1, l2)
        let darker = min(l1, l2)
        return (lighter + 0.05) / (darker + 0.05)
    }
}

struct AmbientLightMath: Sendable {
    static let minEV: Double = -2.0
    static let maxEV: Double = 10.0
    static let minExifBV: Double = -4.0
    static let maxExifBV: Double = 8.0

    /// Computes scene exposure value (EV100) from camera auto-exposure telemetry.
    static func exposureValue(
        lensAperture: Float,
        exposureDurationSeconds: Double,
        iso: Float,
        exposureTargetOffset: Float = 0.0
    ) -> Double? {
        guard
            lensAperture.isFinite, lensAperture > 0,
            exposureDurationSeconds.isFinite, exposureDurationSeconds > 0,
            iso.isFinite, iso > 0,
            exposureTargetOffset.isFinite
        else {
            return nil
        }

        let aperture = Double(lensAperture)
        let rawEV = log2((aperture * aperture) / exposureDurationSeconds) - log2(Double(iso) / 100.0)
        let ev = rawEV + Double(exposureTargetOffset)
        return ev.isFinite ? ev : nil
    }

    static func normalizedLightLevel(fromEV ev: Double) -> Double {
        guard ev.isFinite else { return 0.0 }
        return min(max((ev - minEV) / (maxEV - minEV), 0.0), 1.0)
    }

    static func normalizedLightLevel(fromExifBrightnessValue bv: Double) -> Double {
        guard bv.isFinite else { return 0.0 }
        return min(max((bv - minExifBV) / (maxExifBV - minExifBV), 0.0), 1.0)
    }

    /// Maps normalized ambient light [0, 1] to a dark-room screen brightness [0.01, 0.70].
    static func targetScreenBrightness(forLightLevel light: Double) -> Double {
        let clamped = min(max(light, 0.0), 1.0)
        return 0.01 + pow(clamped, 1.6) * 0.69
    }

    /// Exponential moving average smoothing for flicker-free dimming transitions.
    static func smoothed(current: Double, sample: Double, alpha: Double = 0.20) -> Double {
        let c = min(max(current, 0.0), 1.0)
        let s = min(max(sample, 0.0), 1.0)
        let a = min(max(alpha, 0.0), 1.0)
        return min(max(c + a * (s - c), 0.0), 1.0)
    }
}

struct WarmLightPalette: Equatable, Sendable {
    let lightLevel: Double

    init(lightLevel: Double) {
        self.lightLevel = min(max(lightLevel.isFinite ? lightLevel : 0.0, 0.0), 1.0)
    }

    var backgroundBase: RGBColor {
        .lerp(RGBColor(0.035, 0.022, 0.006), RGBColor(0.075, 0.055, 0.020), t: lightLevel)
    }

    var ambientGlow: RGBColor {
        .lerp(RGBColor(0.86, 0.48, 0.04), RGBColor(0.96, 0.72, 0.18), t: lightLevel)
    }

    var ambientGlowPlayingOpacity: Double {
        0.16 + (0.24 - 0.16) * lightLevel
    }

    var ambientGlowIdleOpacity: Double {
        0.05 + (0.10 - 0.05) * lightLevel
    }

    var buttonPausedTop: RGBColor {
        .lerp(RGBColor(0.095, 0.063, 0.022), RGBColor(0.155, 0.118, 0.047), t: lightLevel)
    }

    var buttonPausedBottom: RGBColor {
        .lerp(RGBColor(0.063, 0.042, 0.014), RGBColor(0.110, 0.082, 0.031), t: lightLevel)
    }

    var buttonPlayingTop: RGBColor {
        .lerp(RGBColor(0.155, 0.098, 0.028), RGBColor(0.225, 0.168, 0.062), t: lightLevel)
    }

    var buttonPlayingBottom: RGBColor {
        .lerp(RGBColor(0.102, 0.065, 0.018), RGBColor(0.160, 0.118, 0.042), t: lightLevel)
    }

    var buttonPausedRim: RGBColor {
        .lerp(RGBColor(0.92, 0.66, 0.18, a: 0.28), RGBColor(0.96, 0.76, 0.28, a: 0.38), t: lightLevel)
    }

    var buttonPlayingRim: RGBColor {
        .lerp(RGBColor(0.96, 0.68, 0.16, a: 0.64), RGBColor(0.99, 0.80, 0.28, a: 0.82), t: lightLevel)
    }

    var buttonTopSheen: RGBColor {
        .lerp(RGBColor(0.98, 0.76, 0.24), RGBColor(0.99, 0.84, 0.36), t: lightLevel)
    }

    var auraInner: RGBColor {
        .lerp(RGBColor(0.96, 0.68, 0.16, a: 0.24), RGBColor(0.98, 0.78, 0.26, a: 0.34), t: lightLevel)
    }

    var auraOuter: RGBColor {
        .lerp(RGBColor(0.92, 0.58, 0.10, a: 0.13), RGBColor(0.96, 0.70, 0.18, a: 0.20), t: lightLevel)
    }

    var glyph: RGBColor {
        .lerp(RGBColor(0.91, 0.62, 0.13), RGBColor(0.98, 0.82, 0.34), t: lightLevel)
    }

    var headerText: RGBColor {
        .lerp(RGBColor(0.76, 0.52, 0.12), RGBColor(0.86, 0.67, 0.24), t: lightLevel)
    }

    var idleStatusText: RGBColor {
        .lerp(RGBColor(0.76, 0.52, 0.12), RGBColor(0.86, 0.67, 0.24), t: lightLevel)
    }

    var playingStatusText: RGBColor {
        .lerp(RGBColor(0.91, 0.62, 0.14), RGBColor(0.98, 0.82, 0.34), t: lightLevel)
    }

    var clockText: RGBColor {
        .lerp(RGBColor(0.91, 0.62, 0.14), RGBColor(0.98, 0.82, 0.34), t: lightLevel)
    }

    var errorText: RGBColor {
        .lerp(RGBColor(0.96, 0.54, 0.24), RGBColor(0.98, 0.62, 0.30), t: lightLevel)
    }
}
