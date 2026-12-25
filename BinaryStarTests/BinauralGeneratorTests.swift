//
//  BinauralGeneratorTests.swift
//  BinaryStarTests
//

import Foundation
import Testing
@testable import BinaryStar

private let sampleRates = [44_100.0, 48_000.0]

private func tones(_ left: Double, _ right: Double, noise: Double = 0, playing: Bool = true) -> ToneTargets {
    ToneTargets(tones: TonePair(left: left, right: right), noiseLevel: noise, isPlaying: playing)
}

struct ToneTests {
    @Test(arguments: sampleRates, [(200.0, 206.0), (40.0, 1_000.0), (1_000.0, 40.0), (432.5, 428.1)])
    func eachEarHasItsRequestedFrequency(sampleRate: Double, pair: (Double, Double)) {
        var recorder = Recorder(sampleRate: sampleRate)
        recorder.record(tones(pair.0, pair.1), seconds: 2)
        recorder.discard()
        recorder.record(tones(pair.0, pair.1), seconds: 5)

        #expect(abs(measuredFrequency(of: recorder.left, sampleRate: sampleRate) - pair.0) < 0.1)
        #expect(abs(measuredFrequency(of: recorder.right, sampleRate: sampleRate) - pair.1) < 0.1)
    }

    @Test(arguments: sampleRates)
    func frequencyIsCorrectAfterALiveChange(sampleRate: Double) {
        var recorder = Recorder(sampleRate: sampleRate)
        recorder.record(tones(200, 206), seconds: 2)
        recorder.record(tones(310.5, 299.5), seconds: 0.06)
        recorder.discard()
        recorder.record(tones(310.5, 299.5), seconds: 5)

        #expect(abs(measuredFrequency(of: recorder.left, sampleRate: sampleRate) - 310.5) < 0.1)
        #expect(abs(measuredFrequency(of: recorder.right, sampleRate: sampleRate) - 299.5) < 0.1)
    }

    @Test(arguments: sampleRates)
    func neitherEarContainsTheOtherTone(sampleRate: Double) {
        var recorder = Recorder(sampleRate: sampleRate)
        recorder.record(tones(200, 206), seconds: 2)
        recorder.discard()
        recorder.record(tones(200, 206), seconds: 2)

        #expect(abs(amplitude(of: 200, in: recorder.left, sampleRate: sampleRate) - 0.25) < 0.0001)
        #expect(abs(amplitude(of: 206, in: recorder.right, sampleRate: sampleRate) - 0.25) < 0.0001)
        #expect(amplitude(of: 206, in: recorder.left, sampleRate: sampleRate) < 0.000_001)
        #expect(amplitude(of: 200, in: recorder.right, sampleRate: sampleRate) < 0.000_001)
        // Stronger: remove the ear's own tone, and nothing at all is left.
        #expect(largestResidual(afterRemoving: 200, from: recorder.left, sampleRate: sampleRate) < 0.000_001)
        #expect(largestResidual(afterRemoving: 206, from: recorder.right, sampleRate: sampleRate) < 0.000_001)
    }
}

struct SmoothnessTests {
    /// The steepest a wave can be with this highest frequency, plus the slope of the fastest fade.
    private func stepLimit(highestFrequency: Double, sampleRate: Double) -> Double {
        let tone = 2 * 0.25 * sin(.pi * highestFrequency / sampleRate)
        let fade = 0.25 * 1.5 / (BinauralGenerator.fadeOutDuration * sampleRate)
        return (tone + fade) * 1.01
    }

    /// The same idea for changes in slope, with room for the start of a glide.
    private func bendLimit(highestFrequency: Double, sampleRate: Double) -> Double {
        let angle = 2 * .pi * highestFrequency / sampleRate
        return 0.25 * angle * angle * 1.5
    }

    @Test(arguments: sampleRates)
    func changingFrequencyNeverJumps(sampleRate: Double) {
        var recorder = Recorder(sampleRate: sampleRate)
        recorder.record(tones(200, 206), seconds: 1.6)
        for (left, right) in [(210.0, 190.0), (180, 220), (200.5, 206.5), (220, 180), (200, 206)] {
            // Shorter than the 50 ms glide, so some changes interrupt others.
            recorder.record(tones(left, right), seconds: 0.03)
        }
        recorder.record(tones(200, 206), seconds: 0.2)

        for channel in [recorder.left, recorder.right] {
            #expect(largestStep(channel) < stepLimit(highestFrequency: 220, sampleRate: sampleRate))
            #expect(largestBend(channel) < bendLimit(highestFrequency: 220, sampleRate: sampleRate))
        }
    }

    @Test(arguments: sampleRates)
    func jumpingAcrossTheWholeRangeNeverJumps(sampleRate: Double) {
        var recorder = Recorder(sampleRate: sampleRate)
        recorder.record(tones(40, 1_000), seconds: 1.6)
        for _ in 0..<5 {
            recorder.record(tones(1_000, 40), seconds: 0.07)
            recorder.record(tones(40, 1_000), seconds: 0.02)
        }

        for channel in [recorder.left, recorder.right] {
            #expect(largestStep(channel) < stepLimit(highestFrequency: 1_000, sampleRate: sampleRate))
        }
    }

    @Test(arguments: sampleRates)
    func startingAndStoppingNeverJumps(sampleRate: Double) {
        var recorder = Recorder(sampleRate: sampleRate)
        // Includes taps far faster than either fade can finish.
        for (playing, seconds) in [(true, 0.4), (false, 0.05), (true, 0.02), (false, 0.01), (true, 1.7),
                                   (false, 0.2), (true, 0.03), (false, 0.7), (true, 0.5), (false, 0.6)] {
            recorder.record(tones(200, 206, playing: playing), seconds: seconds)
        }

        #expect(recorder.generator.isSilent)
        for channel in [recorder.left, recorder.right] {
            #expect(channel.first.map { abs($0) < 0.0001 } == true)
            #expect(channel.last == 0)
            #expect(largestStep(channel) < stepLimit(highestFrequency: 206, sampleRate: sampleRate))
            #expect(largestBend(channel) < bendLimit(highestFrequency: 206, sampleRate: sampleRate))
        }
    }

    @Test(arguments: sampleRates)
    func fadesTakeTheIntendedTime(sampleRate: Double) {
        var recorder = Recorder(sampleRate: sampleRate)
        recorder.record(tones(200, 206), seconds: 0.75)
        // Halfway through the fade-in, the level is half of 0.25.
        #expect(abs(peak(recorder.left.suffix(Int(sampleRate * 0.005))) - 0.125) < 0.005)
        recorder.record(tones(200, 206), seconds: 0.76)
        #expect(abs(peak(recorder.left.suffix(Int(sampleRate * 0.005))) - 0.25) < 0.001)

        recorder.record(tones(200, 206, playing: false), seconds: 0.45)
        #expect(!recorder.generator.isSilent)
        recorder.record(tones(200, 206, playing: false), seconds: 0.06)
        #expect(recorder.generator.isSilent)

        recorder.discard()
        recorder.record(tones(200, 206, playing: false), seconds: 0.1)
        #expect(peak(recorder.left) == 0 && peak(recorder.right) == 0)
    }

    @Test(arguments: sampleRates)
    func noiseLevelChangesFadeIn(sampleRate: Double) {
        var recorder = Recorder(sampleRate: sampleRate)
        var toneOnly = Recorder(sampleRate: sampleRate)
        for noise in [0.0, 1.0] {
            recorder.discard()
            toneOnly.discard()
            recorder.record(tones(200, 206, noise: noise), seconds: 1.6)
            toneOnly.record(tones(200, 206), seconds: 1.6)
        }

        // After the change to 100%, the noise must grow with the 50 ms ramp.
        let rampLength = Int(sampleRate * BinauralGenerator.smoothingDuration)
        for index in 0..<rampLength {
            let noise = Double(abs(recorder.left[index] - toneOnly.left[index]))
            let limit = BinauralGenerator.noiseCap * Double(index + 1) / Double(rampLength)
            #expect(noise <= limit + 0.000_001)
        }
    }

    // MARK: - Several pairs

    private func layers(_ first: TonePair, _ second: TonePair? = nil, _ third: TonePair? = nil) -> ToneTargets {
        ToneTargets(tones: first, secondPair: second, thirdPair: third, noiseLevel: 0, isPlaying: true)
    }

    /// Fading a pair in or out changes the levels a little with every sample.
    private func expectNoJumps(in recorder: Recorder, highestFrequency: Double) {
        let limit = stepLimit(highestFrequency: highestFrequency, sampleRate: recorder.sampleRate) + 1 / recorder.sampleRate
        for channel in [recorder.left, recorder.right] {
            #expect(largestStep(channel) < limit)
        }
    }

    @Test(arguments: sampleRates)
    func switchingPairsNeverJumps(sampleRate: Double) {
        let first = TonePair(left: 200, right: 206)
        let second = TonePair(left: 300, right: 310)
        let third = TonePair(left: 500, right: 504)
        var recorder = Recorder(sampleRate: sampleRate)
        recorder.record(layers(first), seconds: 1.6)
        // Each alone, both together, and one coming in as the other goes out.
        for targets in [layers(first, second), layers(first, second, third), layers(first, nil, third),
                        layers(first, second), layers(first), layers(first, second, third), layers(first)] {
            recorder.record(targets, seconds: 1.6)
        }
        // Many times faster than the fade.
        for step in 0..<60 {
            recorder.record(
                layers(first, step.isMultiple(of: 2) ? second : nil, step.isMultiple(of: 3) ? third : nil),
                seconds: [0.01, 0.07, 0.002, 0.3][step % 4]
            )
        }
        recorder.record(layers(first, second), seconds: 0.1)
        expectNoJumps(in: recorder, highestFrequency: 504)
    }

    @Test(arguments: sampleRates)
    func movingAllSixFrequenciesNeverJumps(sampleRate: Double) {
        var recorder = Recorder(sampleRate: sampleRate)
        let low = layers(TonePair(left: 40, right: 50), TonePair(left: 140, right: 130), TonePair(left: 240, right: 270))
        let high = layers(TonePair(left: 800, right: 700), TonePair(left: 900, right: 950), TonePair(left: 1_000, right: 990))
        recorder.record(low, seconds: 1.6)
        for _ in 0..<5 {
            recorder.record(high, seconds: 0.07)
            // Shorter than the 50 ms glide.
            recorder.record(low, seconds: 0.02)
        }
        expectNoJumps(in: recorder, highestFrequency: 1_000)
    }

    @Test(arguments: sampleRates)
    func favoritesWithOneAndThreePairsNeverJump(sampleRate: Double) {
        let one = Sound(left: 200, right: 206, noiseLevel: 0, noiseType: .pink)
        let three = Sound(
            left: 100, right: 104, noiseLevel: 0, noiseType: .pink,
            extraPairs: [TonePair(left: 300, right: 304), TonePair(left: 500, right: 504)]
        )
        var settings = Settings()
        var recorder = Recorder(sampleRate: sampleRate)
        for (sound, seconds) in [(one, 1.6), (three, 2), (one, 2), (three, 0.4), (one, 0.1), (three, 0.02), (one, 1), (three, 2)] {
            settings.sound = sound
            recorder.record(ToneControls(settings).playingTargets, seconds: seconds)
        }
        expectNoJumps(in: recorder, highestFrequency: 504)
    }

    @Test func cuttingIsImmediateAndFadesBackIn() {
        var generator = BinauralGenerator(sampleRate: 48_000)
        var left = [Float](repeating: 0, count: 96_000)
        var right = left
        generator.render(tones(200, 206, noise: 1), left: &left, right: &right, frameCount: 96_000)
        generator.cut()
        generator.render(tones(200, 206, noise: 1, playing: false), left: &left, right: &right, frameCount: 512)
        #expect(peak(left[..<512]) == 0 && peak(right[..<512]) == 0)
        generator.render(tones(200, 206, noise: 1), left: &left, right: &right, frameCount: 512)
        #expect(peak(left[..<512]) < 0.001 && peak(right[..<512]) < 0.001)
    }
}

struct NoiseTests {
    /// Three minutes of full noise per ear, with the tones subtracted so that
    /// only the noise is left. Also checks the complete signal for clipping.
    @Test(arguments: sampleRates)
    func fullNoiseAlmostNeverHitsTheCapAndNeverClips(sampleRate: Double) {
        var recorder = Recorder(sampleRate: sampleRate)
        var toneOnly = Recorder(sampleRate: sampleRate)
        recorder.record(tones(1_000, 40, noise: 1), seconds: 1.6)
        toneOnly.record(tones(1_000, 40), seconds: 1.6)

        var loudestOutput = 0.0
        var loudestNoise = 0.0
        var cappedSamples = 0
        var sampleCount = 0
        for _ in 0..<18 {
            recorder.discard()
            toneOnly.discard()
            recorder.record(tones(1_000, 40, noise: 1), seconds: 10)
            toneOnly.record(tones(1_000, 40), seconds: 10)
            for (mixed, tone) in [(recorder.left, toneOnly.left), (recorder.right, toneOnly.right)] {
                loudestOutput = max(loudestOutput, peak(mixed))
                for index in mixed.indices {
                    let noise = Double(abs(mixed[index] - tone[index]))
                    loudestNoise = max(loudestNoise, noise)
                    if noise > BinauralGenerator.noiseCap - 0.000_01 { cappedSamples += 1 }
                }
                sampleCount += mixed.count
            }
        }

        print("Noise at \(sampleRate) Hz: peak \(loudestNoise), \(cappedSamples) of \(sampleCount) capped, output peak \(loudestOutput)")
        // Fewer than one sample in a million, or about 17 across both ears.
        #expect(Double(cappedSamples) < Double(sampleCount) / 1_000_000)
        #expect(loudestOutput <= 0.95 + 0.000_001)
    }

    @Test(arguments: sampleRates)
    func noiseHasTheIntendedLevelAndDiffersBetweenEars(sampleRate: Double) {
        var recorder = Recorder(sampleRate: sampleRate)
        var toneOnly = Recorder(sampleRate: sampleRate)
        for noise in [1.0, 0.2] {
            recorder.record(tones(200, 206, noise: noise), seconds: 1.6)
            toneOnly.record(tones(200, 206), seconds: 1.6)
            recorder.discard()
            toneOnly.discard()
            recorder.record(tones(200, 206, noise: noise), seconds: 20)
            toneOnly.record(tones(200, 206), seconds: 20)

            let left = zip(recorder.left, toneOnly.left).map { $0 - $1 }
            let right = zip(recorder.right, toneOnly.right).map { $0 - $1 }
            let expected = BinauralGenerator.noiseLevel * noise
            #expect(abs(rms(left) / expected - 1) < 0.05)
            #expect(abs(rms(right) / expected - 1) < 0.05)

            let overlap = zip(left, right).reduce(0) { $0 + Double($1.0) * Double($1.1) } / Double(left.count)
            #expect(abs(overlap / (expected * expected)) < 0.05)
        }
    }

    /// Pink means equal energy per octave, so energy per Hz halves each time
    /// the frequency doubles.
    @Test func noiseIsPink() {
        let sampleRate = 48_000.0
        var noise = PinkNoise(seed: 1)
        let probes = [250.0, 500, 1_000, 2_000, 4_000, 8_000]
        var energy = [Double](repeating: 0, count: probes.count)
        // Averages many short blocks, measuring several neighboring frequencies per probe.
        for _ in 0..<150 {
            let block = (0..<4_800).map { _ in Float(noise.next()) }
            for (index, probe) in probes.enumerated() {
                for offset in [-20.0, -10, 0, 10, 20] {
                    let level = amplitude(of: probe + offset, in: block, sampleRate: sampleRate)
                    energy[index] += level * level
                }
            }
        }

        for index in 1..<probes.count {
            let decibels = 10 * log10(energy[index] / energy[index - 1])
            #expect(abs(decibels + 3) < 1, "\(probes[index]) Hz is \(decibels) dB from the octave below")
        }
    }
}
