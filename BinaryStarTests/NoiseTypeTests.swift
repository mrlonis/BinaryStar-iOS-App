//
//  NoiseTypeTests.swift
//  BinaryStarTests
//

import Foundation
import Testing
@testable import BinaryStar

private let sampleRates = [44_100.0, 48_000.0]

private func full(_ type: NoiseType) -> ToneTargets {
    // The widest tones, so that the output's peak is a fair test of the headroom.
    ToneTargets(tones: TonePair(left: 1_000, right: 40), noiseLevel: 1, noiseType: type, isPlaying: true)
}

struct NoiseSourceTests {
    /// Pink noise as it was before there was a choice of sounds, so that saved
    /// favorites keep sounding the same. Every bit of every sample counts.
    @Test(arguments: [
        (BinauralGenerator.noiseSeeds.left, 0x81FF_2F79_9F33_45BA),
        (BinauralGenerator.noiseSeeds.right, 0xE90F_C4E1_9AF9_0B41),
    ] as [(UInt64, UInt64)])
    func pinkNoiseIsStillTheSame(seed: UInt64, fingerprint: UInt64) {
        var noise = PinkNoise(seed: seed)
        var hash: UInt64 = 0xCBF2_9CE4_8422_2325
        for _ in 0..<100_000 { hash = (hash ^ noise.next().bitPattern) &* 0x100_0000_01B3 }
        #expect(hash == fingerprint)
    }

    @Test(arguments: sampleRates)
    func generatorAddsPinkNoiseUnchanged(sampleRate: Double) {
        for level in [1.0, 0.2] {
            var recorder = NoiseRecorder(sampleRate: sampleRate)
            var targets = full(.pink)
            targets.noiseLevel = level
            let start = Int(1.6 * sampleRate)
            _ = recorder.record(targets, seconds: 1.6)
            let (left, right) = recorder.record(targets, seconds: 5)

            for (channel, seed) in [(left, BinauralGenerator.noiseSeeds.left), (right, BinauralGenerator.noiseSeeds.right)] {
                var pink = PinkNoise(seed: seed)
                for _ in 0..<start { _ = pink.next() }
                var largest = 0.0
                for sample in channel {
                    let expected = max(-0.7, min(0.7, pink.next() * 0.125 * level))
                    largest = max(largest, abs(Double(sample) - expected))
                }
                // The output is rounded to 32 bits with the tone added, which is
                // the only reason that this isn't zero.
                #expect(largest < 1.0e-7)
            }
        }
    }

    /// Average change in level each time the frequency doubles, from 250 Hz to 8 kHz.
    private func decibelsPerOctave(sampleRate: Double, _ next: () -> Double) -> [Double] {
        let probes = [250.0, 500, 1_000, 2_000, 4_000, 8_000]
        var energy = [Double](repeating: 0, count: probes.count)
        // Averages many short blocks, measuring several neighboring frequencies per probe.
        for _ in 0..<150 {
            let block = (0..<Int(sampleRate / 10)).map { _ in Float(next()) }
            for (index, probe) in probes.enumerated() {
                for offset in [-20.0, -10, 0, 10, 20] {
                    let level = amplitude(of: probe + offset, in: block, sampleRate: sampleRate)
                    energy[index] += level * level
                }
            }
        }
        return zip(energy, energy.dropFirst()).map { 10 * log10($1 / $0) }
    }

    @Test(arguments: sampleRates)
    func whiteNoiseIsFlat(sampleRate: Double) {
        var noise = WhiteNoise(seed: 1)
        for change in decibelsPerOctave(sampleRate: sampleRate, { noise.next() }) {
            #expect(abs(change) < 1)
        }
    }

    @Test(arguments: sampleRates)
    func brownNoiseFallsTwiceAsSteeplyAsPink(sampleRate: Double) {
        var noise = BrownNoise(seed: 1, sampleRate: sampleRate)
        for change in decibelsPerOctave(sampleRate: sampleRate, { noise.next() }) {
            #expect(abs(change + 6) < 1.2)
        }
    }

    @Test func everySeedIsDifferent() {
        // The two ears' own seeds, everything made from them, and some waves.
        let ears = [BinauralGenerator.noiseSeeds.left, BinauralGenerator.noiseSeeds.right]
        var seeds = ears
        for start in ears + [1, 2, .max] {
            var sequence = SeedSequence(start)
            for _ in 0..<20 { seeds.append(sequence.next()) }
        }
        #expect(Set(seeds).count == seeds.count)
        #expect(!seeds.contains(0))
    }
}

struct NoiseLevelTests {
    struct Expected: Sendable {
        let type: NoiseType
        let rms: Double
        let tolerance: Double
        /// How much louder the loud seconds are than the quiet ones, in dB.
        var range = 0.0
    }

    private static let sounds: [(Double, Expected)] = sampleRates.flatMap { sampleRate in
        [
            Expected(type: .white, rms: 0.084, tolerance: 0.05),
            Expected(type: .brown, rms: sampleRate == 48_000 ? 0.143 : 0.150, tolerance: 0.06),
            Expected(type: .oceanSwells, rms: 0.075, tolerance: 0.15, range: 6),
            Expected(type: .oceanSurf, rms: 0.064, tolerance: 0.15, range: 9),
        ].map { (sampleRate, $0) }
    }

    /// Everything that needs a long recording, checked on a single one because
    /// rendering is the slow part. Pink has its own, stricter test.
    @Test(arguments: sounds)
    func threeMinutesAtFullLevel(sampleRate: Double, expected: Expected) {
        var recorder = NoiseRecorder(sampleRate: sampleRate)
        _ = recorder.record(full(expected.type), seconds: 1.6)

        var seconds: (left: [Double], right: [Double]) = ([], [])
        var loudestOutput = 0.0
        var cappedSamples = 0
        var overlap = 0.0
        for _ in 0..<180 {
            let (left, right) = recorder.record(full(expected.type), seconds: 1)
            seconds.left.append(rms(left))
            seconds.right.append(rms(right))
            loudestOutput = max(loudestOutput, peak(recorder.mixed.left), peak(recorder.mixed.right))
            for index in left.indices {
                overlap += Double(left[index]) * Double(right[index])
                if abs(left[index]) > 0.699_99 { cappedSamples += 1 }
                if abs(right[index]) > 0.699_99 { cappedSamples += 1 }
            }
        }

        let sampleCount = 180 * sampleRate
        var levels: [Double] = []
        for ear in [seconds.left, seconds.right] {
            let level = sqrt(ear.reduce(0) { $0 + $1 * $1 } / 180)
            levels.append(level)
            #expect(abs(level / expected.rms - 1) < expected.tolerance)

            let sorted = ear.sorted()
            let range = 20 * log10(sorted[Int(0.95 * 179)] / sorted[Int(0.1 * 179)])
            #expect(range >= expected.range)
            #expect(sorted[0] > expected.rms / 3, "It never goes silent, even between waves")
            print("\(expected.type) at \(sampleRate) Hz: RMS \(level), \(range) dB from quiet to loud, "
                + "quietest second \(sorted[0]), \(cappedSamples) of \(2 * sampleCount) capped, output peak \(loudestOutput)")
        }
        #expect(abs(overlap / sampleCount) / (levels[0] * levels[1]) < 0.05, "The ears are unrelated")
        #expect(Double(cappedSamples) < 2 * sampleCount * 10 / 1_000_000)
        #expect(loudestOutput <= 0.95 + 0.000_001)
    }

    /// At 0%, an ear has nothing but its own tone, whichever sound is chosen.
    @Test(arguments: sampleRates, NoiseType.allCases)
    func noNoiseMeansOnlyTheTone(sampleRate: Double, type: NoiseType) {
        var targets = ToneTargets(noiseLevel: 0, noiseType: type, isPlaying: true)
        var recorder = Recorder(sampleRate: sampleRate)
        recorder.record(targets, seconds: 1.6)
        recorder.discard()
        recorder.record(targets, seconds: 1)
        #expect(largestResidual(afterRemoving: 200, from: recorder.left, sampleRate: sampleRate) < 0.000_001)
        #expect(largestResidual(afterRemoving: 206, from: recorder.right, sampleRate: sampleRate) < 0.000_001)

        // And again after the noise has been heard and turned down.
        targets.noiseLevel = 1
        recorder.record(targets, seconds: 0.5)
        targets.noiseLevel = 0
        recorder.record(targets, seconds: 0.5)
        recorder.discard()
        recorder.record(targets, seconds: 1)
        #expect(largestResidual(afterRemoving: 200, from: recorder.left, sampleRate: sampleRate) < 0.000_001)
        #expect(largestResidual(afterRemoving: 206, from: recorder.right, sampleRate: sampleRate) < 0.000_001)
    }
}
