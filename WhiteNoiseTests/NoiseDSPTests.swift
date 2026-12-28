import AudioToolbox
import XCTest
@testable import WhiteNoise

final class NoiseDSPTests: XCTestCase {
    func testNonInterleavedStereoBufferProducesFiniteBoundedDecorrelatedAudio() {
        var dsp = NoiseDSP(sampleRate: 44_100, fadeInSeconds: 0.01)
        let frameCount = 2_048

        var left = [Float](repeating: 0, count: frameCount)
        var right = [Float](repeating: 0, count: frameCount)

        left.withUnsafeMutableBufferPointer { leftBuf in
            right.withUnsafeMutableBufferPointer { rightBuf in
                let list = AudioBufferList.allocate(maximumBuffers: 2)
                defer { free(list.unsafeMutablePointer) }
                list[0] = AudioBuffer(
                    mNumberChannels: 1,
                    mDataByteSize: UInt32(frameCount * MemoryLayout<Float>.size),
                    mData: leftBuf.baseAddress
                )
                list[1] = AudioBuffer(
                    mNumberChannels: 1,
                    mDataByteSize: UInt32(frameCount * MemoryLayout<Float>.size),
                    mData: rightBuf.baseAddress
                )
                dsp.fill(audioBufferList: list.unsafeMutablePointer, frameCount: frameCount, targetGain: 1.0)
            }
        }

        var differences = 0
        var nonZero = 0
        for i in 0..<frameCount {
            XCTAssertTrue(left[i].isFinite)
            XCTAssertTrue(right[i].isFinite)
            XCTAssertGreaterThanOrEqual(left[i], -1.0)
            XCTAssertLessThanOrEqual(left[i], 1.0)
            XCTAssertGreaterThanOrEqual(right[i], -1.0)
            XCTAssertLessThanOrEqual(right[i], 1.0)
            if left[i] != right[i] { differences += 1 }
            if left[i] != 0.0 { nonZero += 1 }
        }
        XCTAssertGreaterThan(nonZero, frameCount - 10)
        XCTAssertGreaterThan(differences, frameCount - 10)
    }

    func testMonoBufferFillWorks() {
        var dsp = NoiseDSP(sampleRate: 48_000, fadeInSeconds: 0.01)
        let frameCount = 1_024
        var mono = [Float](repeating: 0, count: frameCount)

        mono.withUnsafeMutableBufferPointer { buf in
            var abl = AudioBufferList(
                mNumberBuffers: 1,
                mBuffers: AudioBuffer(
                    mNumberChannels: 1,
                    mDataByteSize: UInt32(frameCount * MemoryLayout<Float>.size),
                    mData: buf.baseAddress
                )
            )
            withUnsafeMutablePointer(to: &abl) { ptr in
                dsp.fill(audioBufferList: ptr, frameCount: frameCount, targetGain: 1.0)
            }
        }

        XCTAssertTrue(mono.allSatisfy { $0.isFinite && abs($0) <= 1.0 })
        let rms = sqrt(mono.reduce(Float(0)) { $0 + $1 * $1 } / Float(frameCount))
        XCTAssertGreaterThan(rms, 0.02)
    }

    func testInterleavedStereoBufferFillWorks() {
        var dsp = NoiseDSP(sampleRate: 44_100, fadeInSeconds: 0.01)
        let frameCount = 1_024
        var interleaved = [Float](repeating: 0, count: frameCount * 2)

        interleaved.withUnsafeMutableBufferPointer { buf in
            var abl = AudioBufferList(
                mNumberBuffers: 1,
                mBuffers: AudioBuffer(
                    mNumberChannels: 2,
                    mDataByteSize: UInt32(frameCount * 2 * MemoryLayout<Float>.size),
                    mData: buf.baseAddress
                )
            )
            withUnsafeMutablePointer(to: &abl) { ptr in
                dsp.fill(audioBufferList: ptr, frameCount: frameCount, targetGain: 1.0)
            }
        }

        var decorrelated = 0
        for frame in 0..<frameCount {
            let l = interleaved[frame * 2]
            let r = interleaved[frame * 2 + 1]
            XCTAssertTrue(l.isFinite && r.isFinite)
            XCTAssertLessThanOrEqual(abs(l), 1.0)
            XCTAssertLessThanOrEqual(abs(r), 1.0)
            if l != r { decorrelated += 1 }
        }
        XCTAssertGreaterThan(decorrelated, frameCount - 10)
    }

    func testFadeInAndFadeOutEnvelopes() {
        let sampleRate = 44_100.0
        var dsp = NoiseDSP(sampleRate: sampleRate, fadeInSeconds: 0.05, fadeOutSeconds: 0.05)

        let first = dsp.nextStereoSample(targetGain: 1.0)
        XCTAssertLessThan(abs(first.left), 0.001, "Fade-in should start near silence")
        XCTAssertLessThan(abs(first.right), 0.001)

        // Advance past fade-in.
        for _ in 0..<3_000 {
            _ = dsp.nextStereoSample(targetGain: 1.0)
        }
        XCTAssertEqual(dsp.currentGain, 1.0, accuracy: 0.0001)

        // Fade out past fadeOutSeconds.
        for _ in 0..<3_000 {
            _ = dsp.nextStereoSample(targetGain: 0.0)
        }
        XCTAssertEqual(dsp.currentGain, 0.0, accuracy: 0.0001)
        let silenced = dsp.nextStereoSample(targetGain: 0.0)
        XCTAssertEqual(silenced.left, 0.0)
        XCTAssertEqual(silenced.right, 0.0)
    }

    func testRapidTargetFlipRemainsBoundedAndClickFree() {
        var dsp = NoiseDSP(sampleRate: 44_100, fadeInSeconds: 0.05, fadeOutSeconds: 0.05)
        var prevLeft: Float = 0.0
        var maxDelta: Float = 0.0

        for i in 0..<10_000 {
            let target: Float = (i % 600 < 300) ? 1.0 : 0.0
            let sample = dsp.nextStereoSample(targetGain: target)
            XCTAssertTrue(sample.left.isFinite && sample.right.isFinite)
            XCTAssertLessThanOrEqual(abs(sample.left), 1.0)
            let delta = abs(sample.left - prevLeft)
            if delta > maxDelta { maxDelta = delta }
            prevLeft = sample.left
        }

        // With masterGain 0.45 and Gaussian-approx white noise, deltas stay well below full-scale clicks.
        XCTAssertLessThan(maxDelta, 0.6)
    }

    func testDCOffsetAndHeadroomRMS() {
        let sampleCount = 44_100
        var dsp = NoiseDSP(sampleRate: 44_100, fadeInSeconds: 0.02)

        // Warm up past fade-in.
        for _ in 0..<2_000 {
            _ = dsp.nextStereoSample(targetGain: 1.0)
        }

        var sum: Double = 0.0
        var sumSq: Double = 0.0
        for _ in 0..<sampleCount {
            let s = Double(dsp.nextStereoSample(targetGain: 1.0).left)
            sum += s
            sumSq += s * s
        }

        let mean = sum / Double(sampleCount)
        let rms = sqrt(sumSq / Double(sampleCount))

        XCTAssertLessThan(abs(mean), 0.03)
        XCTAssertGreaterThan(rms, 0.05)
        XCTAssertLessThan(rms, 0.30)
    }

    func testRenderKernelTargetGainAndPrepareForStart() {
        let kernel = NoiseRenderKernel()
        XCTAssertEqual(kernel.targetGain, 0.0)

        kernel.setTargetGain(1.5)
        XCTAssertEqual(kernel.targetGain, 1.0)

        kernel.setTargetGain(-0.5)
        XCTAssertEqual(kernel.targetGain, 0.0)

        kernel.setTargetGain(1.0)
        kernel.prepareForStart(sampleRate: 48_000)

        let frameCount = 512
        var left = [Float](repeating: 0, count: frameCount)
        var right = [Float](repeating: 0, count: frameCount)

        left.withUnsafeMutableBufferPointer { leftBuf in
            right.withUnsafeMutableBufferPointer { rightBuf in
                let list = AudioBufferList.allocate(maximumBuffers: 2)
                defer { free(list.unsafeMutablePointer) }
                list[0] = AudioBuffer(
                    mNumberChannels: 1,
                    mDataByteSize: UInt32(frameCount * MemoryLayout<Float>.size),
                    mData: leftBuf.baseAddress
                )
                list[1] = AudioBuffer(
                    mNumberChannels: 1,
                    mDataByteSize: UInt32(frameCount * MemoryLayout<Float>.size),
                    mData: rightBuf.baseAddress
                )
                kernel.render(frameCount: frameCount, audioBufferList: list.unsafeMutablePointer)
            }
        }

        XCTAssertLessThan(abs(left[0]), 0.001, "prepareForStart should reset fade envelope to zero")
        XCTAssertTrue(left.allSatisfy { $0.isFinite && abs($0) <= 1.0 })
        XCTAssertTrue(right.allSatisfy { $0.isFinite && abs($0) <= 1.0 })
    }
}
