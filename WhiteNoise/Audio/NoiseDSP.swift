import AudioToolbox
import CoreAudio
import Foundation

struct NoiseDSP: Sendable {
    private var stateLeft: UInt64
    private var stateRight: UInt64
    private var lpLeft: Float = 0.0
    private var lpRight: Float = 0.0
    private var filterAlpha: Float = 0.5
    private var fadeInStep: Float = 0.0001
    private var fadeOutStep: Float = 0.0001
    private(set) var currentGain: Float = 0.0
    private(set) var sampleRate: Double

    let fadeInSeconds: Double
    let fadeOutSeconds: Double
    let masterGain: Float

    init(
        sampleRate: Double = 44_100,
        fadeInSeconds: Double = 0.30,
        fadeOutSeconds: Double = 0.25,
        masterGain: Float = 0.45,
        seedLeft: UInt64 = 0x9E3779B97F4A7C15,
        seedRight: UInt64 = 0xBF58476D1CE4E5B9
    ) {
        self.sampleRate = max(8_000.0, sampleRate)
        self.fadeInSeconds = max(0.001, fadeInSeconds)
        self.fadeOutSeconds = max(0.001, fadeOutSeconds)
        self.masterGain = masterGain
        self.stateLeft = seedLeft == 0 ? 0x9E3779B97F4A7C15 : seedLeft
        self.stateRight = seedRight == 0 ? 0xBF58476D1CE4E5B9 : seedRight
        configure(sampleRate: self.sampleRate)
    }

    mutating func configure(sampleRate: Double) {
        let clampedRate = max(8_000.0, sampleRate)
        self.sampleRate = clampedRate

        // Gentle one-pole low-pass filter to soften ultrasonic hiss above 10 kHz.
        let cutoff = min(10_000.0, clampedRate * 0.45)
        let rc = 1.0 / (2.0 * Double.pi * cutoff)
        let dt = 1.0 / clampedRate
        self.filterAlpha = Float(dt / (rc + dt))

        self.fadeInStep = Float(1.0 / max(1.0, clampedRate * fadeInSeconds))
        self.fadeOutStep = Float(1.0 / max(1.0, clampedRate * fadeOutSeconds))
    }

    mutating func resetFadeToZero() {
        currentGain = 0.0
        lpLeft = 0.0
        lpRight = 0.0
    }

    @inline(__always)
    private static func nextUniform(state: inout UInt64) -> Float {
        // XorShift64* PRNG (zero allocations, fast, deterministic).
        var x = state
        x ^= x >> 12
        x ^= x << 25
        x ^= x >> 27
        state = x
        let value = x &* 0x2545F4914F6CDD1D
        // Map top 24 bits to [-1.0, 1.0].
        let normalized = Float(value >> 40) * (1.0 / 16_777_216.0)
        return normalized * 2.0 - 1.0
    }

    @inline(__always)
    private static func nextFilteredNoise(
        state: inout UInt64,
        lpState: inout Float,
        filterAlpha: Float
    ) -> Float {
        // Average of 3 uniform samples approximates a soft, non-harsh Gaussian distribution.
        let raw = (
            nextUniform(state: &state)
            + nextUniform(state: &state)
            + nextUniform(state: &state)
        ) * (1.0 / 3.0)
        lpState += filterAlpha * (raw - lpState)
        return lpState
    }

    @inline(__always)
    mutating func nextStereoSample(targetGain: Float) -> (left: Float, right: Float) {
        let clampedTarget = min(max(targetGain, 0.0), 1.0)

        if currentGain == 0.0 && clampedTarget == 0.0 {
            return (0.0, 0.0)
        }

        if currentGain < clampedTarget {
            currentGain = min(clampedTarget, currentGain + fadeInStep)
        } else if currentGain > clampedTarget {
            currentGain = max(clampedTarget, currentGain - fadeOutStep)
        }

        let smoothedEnvelope = currentGain * currentGain * (3.0 - 2.0 * currentGain)
        let gain = smoothedEnvelope * masterGain

        let leftRaw = Self.nextFilteredNoise(state: &stateLeft, lpState: &lpLeft, filterAlpha: filterAlpha)
        let rightRaw = Self.nextFilteredNoise(state: &stateRight, lpState: &lpRight, filterAlpha: filterAlpha)
        let left = min(max(leftRaw * gain, -1.0), 1.0)
        let right = min(max(rightRaw * gain, -1.0), 1.0)
        return (left, right)
    }

    mutating func fill(
        audioBufferList: UnsafeMutablePointer<AudioBufferList>,
        frameCount: Int,
        targetGain: Float
    ) {
        let buffers = UnsafeMutableAudioBufferListPointer(audioBufferList)
        guard !buffers.isEmpty, frameCount > 0 else { return }

        if buffers.count == 1 {
            guard let rawData = buffers[0].mData else { return }
            let channels = Int(buffers[0].mNumberChannels)
            let samples = rawData.assumingMemoryBound(to: Float.self)

            if channels <= 1 {
                for frame in 0..<frameCount {
                    samples[frame] = nextStereoSample(targetGain: targetGain).left
                }
            } else {
                for frame in 0..<frameCount {
                    let pair = nextStereoSample(targetGain: targetGain)
                    let base = frame * channels
                    for channel in 0..<channels {
                        samples[base + channel] = (channel & 1 == 0) ? pair.left : pair.right
                    }
                }
            }
            return
        }

        let bufferCount = buffers.count
        for frame in 0..<frameCount {
            let pair = nextStereoSample(targetGain: targetGain)
            for channel in 0..<bufferCount {
                guard let rawData = buffers[channel].mData else { continue }
                let samples = rawData.assumingMemoryBound(to: Float.self)
                samples[frame] = (channel & 1 == 0) ? pair.left : pair.right
            }
        }
    }
}

final class NoiseRenderKernel: @unchecked Sendable {
    // Heap-allocated scalar with Clang __atomic_* relaxed ops gives genuine lock-free,
    // wait-free access on CoreAudio's real-time render thread across iOS 17+.
    private let targetGainBits: UnsafeMutablePointer<UInt32>
    // Accessed exclusively by the audio render thread while running, or before start().
    private var dsp: NoiseDSP

    init(dsp: NoiseDSP = NoiseDSP()) {
        self.dsp = dsp
        self.targetGainBits = .allocate(capacity: 1)
        self.targetGainBits.initialize(to: Float(0.0).bitPattern)
    }

    deinit {
        targetGainBits.deinitialize(count: 1)
        targetGainBits.deallocate()
    }

    var targetGain: Float {
        Float(bitPattern: wn_atomic_uint32_load(targetGainBits))
    }

    func setTargetGain(_ gain: Float) {
        let clamped = min(max(gain, 0.0), 1.0)
        wn_atomic_uint32_store(targetGainBits, clamped.bitPattern)
    }

    /// Must only be called while the audio output engine is stopped.
    func prepareForStart(sampleRate: Double) {
        dsp.configure(sampleRate: sampleRate)
        dsp.resetFadeToZero()
    }

    /// Lock-free, wait-free entry point for CoreAudio's real-time render callback.
    func render(frameCount: Int, audioBufferList: UnsafeMutablePointer<AudioBufferList>) {
        let gain = Float(bitPattern: wn_atomic_uint32_load(targetGainBits))
        dsp.fill(audioBufferList: audioBufferList, frameCount: frameCount, targetGain: gain)
    }
}
