//
//  OceanWaveTests.swift
//  BinaryStarTests
//

import Foundation
import Testing
@testable import BinaryStar

private let sampleRates = [44_100.0, 48_000.0]

/// The two oceans, by name so that test results are readable.
private enum Ocean: CaseIterable {
    case swells, surf

    var shape: OceanShape { self == .swells ? .swells : .surf }
    var type: NoiseType { self == .swells ? .oceanSwells : .oceanSurf }
}

struct OceanWaveTests {
    private struct Start {
        /// Seconds since the clock started.
        let time: Double
        let wave: WaveClock.Wave
        /// The wave that this one replaced, as it was just before.
        let replaced: WaveClock.Wave?
    }

    /// Runs a wave clock by itself, which is far quicker than rendering sound.
    private func starts(_ shape: OceanShape, seed: UInt64 = 1, sampleRate: Double, minutes: Double) -> [Start] {
        var clock = WaveClock(shape, seed: seed, sampleRate: sampleRate)
        clock.start()
        var starts = [Start(time: 0, wave: clock.first!, replaced: nil)]
        let stepDuration = Double(WaveClock.stepLength) / sampleRate
        for step in 1...Int(minutes * 60 / stepDuration) {
            let before = (clock.first, clock.second)
            clock.advance()
            for (wave, previous) in [(clock.first, before.0), (clock.second, before.1)] {
                if let wave, wave.time == 0 {
                    starts.append(Start(time: Double(step) * stepDuration, wave: wave, replaced: previous))
                }
            }
        }
        return starts
    }

    @Test(arguments: sampleRates, Ocean.allCases)
    private func gapsStayInRangeAndVary(sampleRate: Double, ocean: Ocean) {
        let starts = starts(ocean.shape, sampleRate: sampleRate, minutes: 60)
        let gaps = zip(starts, starts.dropFirst()).map { $1.time - $0.time }
        let range = ocean == .swells ? 9.0...14 : 7.0...12
        // A wave begins on the clock's first step after its time comes.
        let step = Double(WaveClock.stepLength) / sampleRate
        #expect(gaps.allSatisfy { $0 >= range.lowerBound - 0.000_001 && $0 <= range.upperBound + step })
        #expect(gaps.min()! < range.lowerBound + 0.5 && gaps.max()! > range.upperBound - 0.5, "They use the whole range")
        #expect(Set(gaps.map { ($0 * 100).rounded() }).count > gaps.count / 3, "They don't settle into a pattern")

        for wave in starts.map(\.wave) {
            #expect(ocean.shape.rise.contains(wave.rise) && ocean.shape.fall.contains(wave.fall))
            #expect((ocean.shape.smallestWave...1).contains(wave.size))
            #expect(abs(wave.lag) <= 0.5)
        }
        #expect(starts.contains { $0.wave.lag > 0.25 } && starts.contains { $0.wave.lag < -0.25 }, "Either ear can be first")
    }

    /// Two waves take turns. Cutting one off to begin another would click.
    @Test(arguments: sampleRates, Ocean.allCases)
    private func aWaveHasFinishedBeforeItsSlotIsReused(sampleRate: Double, ocean: Ocean) {
        let shape = ocean.shape
        // Every wave as long as it can be, and as close together as they can be.
        let worst = OceanShape(
            rise: shape.rise.upperBound...shape.rise.upperBound, fall: shape.fall.upperBound...shape.fall.upperBound,
            gap: shape.gap.lowerBound...shape.gap.lowerBound, smallestWave: shape.smallestWave,
            bed: shape.bed, foam: shape.foam, darkest: shape.darkest, brightest: shape.brightest
        )
        for shape in [shape, worst] {
            let replaced = starts(shape, sampleRate: sampleRate, minutes: 30).compactMap(\.replaced)
            #expect(replaced.count > 120)
            for wave in replaced {
                for isRight in [false, true] {
                    let reading = wave.reading(isRight: isRight)
                    #expect(reading.body == 0 && reading.foam == 0)
                }
            }
        }
    }

    @Test(arguments: Ocean.allCases)
    private func bothSampleRatesHaveTheSameWaves(ocean: Ocean) {
        let slow = starts(ocean.shape, sampleRate: 44_100, minutes: 5)
        let fast = starts(ocean.shape, sampleRate: 48_000, minutes: 5)
        #expect(slow.count == fast.count && slow.count > 20)
        for (slow, fast) in zip(slow, fast) {
            #expect(slow.wave.rise == fast.wave.rise && slow.wave.size == fast.wave.size)
            #expect(abs(slow.time - fast.time) < 0.1)
        }
    }

    /// The left and right levels are the same curve, up to half a second apart.
    @Test func oneEarHearsAWaveAfterTheOther() {
        var wave = WaveClock.Wave(time: 3, rise: 4, fall: 7, size: 1, lag: 0.25)
        let left = wave.reading(isRight: false)
        wave.time += 0.25
        #expect(wave.reading(isRight: true).body == left.body && wave.reading(isRight: true).foam == left.foam)
        #expect(wave.reading(isRight: false).body > left.body)
    }

    @Test(arguments: Ocean.allCases)
    private func everyStartBeginsWithANewWavePartwayUp(ocean: Ocean) {
        var clock = WaveClock(ocean.shape, seed: 1, sampleRate: 48_000)
        var rises: Set<Double> = []
        for _ in 0..<10 {
            clock.start()
            let wave = clock.first!
            #expect(wave.time == wave.rise * 0.45)
            #expect(clock.second == nil, "Nothing is left from before")
            rises.insert(wave.rise)
            for _ in 0..<1_000 { clock.advance() }
        }
        #expect(rises.count == 10)
    }

    // MARK: - In real sound

    private func render(_ type: NoiseType, seed: UInt64, sampleRate: Double, blockSize: Int) -> [Float] {
        var generator = BinauralGenerator(sampleRate: sampleRate, waveSeed: seed)
        let targets = ToneTargets(noiseLevel: 1, noiseType: type, isPlaying: true)
        let count = Int(20 * sampleRate)
        var left = [Float](repeating: 0, count: count)
        var right = left
        left.withUnsafeMutableBufferPointer { left in
            right.withUnsafeMutableBufferPointer { right in
                for start in stride(from: 0, to: count, by: blockSize) {
                    generator.render(
                        targets, left: left.baseAddress! + start, right: right.baseAddress! + start,
                        frameCount: min(blockSize, count - start)
                    )
                }
            }
        }
        return left + right
    }

    @Test(arguments: sampleRates, Ocean.allCases)
    private func theSeedDecidesTheWavesAndBlockSizeDoesNot(sampleRate: Double, ocean: Ocean) {
        let original = render(ocean.type, seed: 5, sampleRate: sampleRate, blockSize: 512)
        for blockSize in [37, 64, 4_096] {
            #expect(render(ocean.type, seed: 5, sampleRate: sampleRate, blockSize: blockSize) == original)
        }
        let other = render(ocean.type, seed: 6, sampleRate: sampleRate, blockSize: 512)
        #expect(largestStep(difference(original, other)) > 0.01)
    }

    /// After a pause, the opening is a different wave each time.
    @Test func resumingBeginsWithADifferentWave() {
        var recorder = NoiseRecorder(sampleRate: 48_000)
        let playing = ToneTargets(noiseLevel: 1, noiseType: .oceanSurf, isPlaying: true)
        var paused = playing
        paused.isPlaying = false
        var openings: [[Double]] = []
        for _ in 0..<3 {
            let opening = recorder.record(playing, seconds: 6).left
            openings.append(stride(from: 0, to: opening.count, by: 24_000).map { rms(Array(opening[$0..<($0 + 24_000)])) })
            _ = recorder.record(paused, seconds: 0.6)
            #expect(recorder.mixed.generator.isSilent)
        }
        for (one, other) in [(0, 1), (1, 2), (0, 2)] {
            let differences = zip(openings[one], openings[other]).map { abs($0 - $1) }
            #expect(differences.max()! > 0.01)
        }
        for opening in openings {
            // The bed alone is near 0.03 at this level.
            #expect(opening[2...5].max()! > 0.05, "A wave is heard within three seconds")
        }
    }
}
