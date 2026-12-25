//
//  NoiseSwitchTests.swift
//  BinaryStarTests
//

import Foundation
import Testing
@testable import BinaryStar

private let sampleRates = [44_100.0, 48_000.0]

private func targets(_ type: NoiseType, level: Double = 1, ending: SessionEnding = .sleep, playing: Bool = true) -> ToneTargets {
    ToneTargets(noiseLevel: level, noiseType: type, ending: ending, isPlaying: playing)
}

private nonisolated extension NoiseMix {
    var gains: [Double] { [white.gain, pink.gain, brown.gain, oceanSwells.gain, oceanSurf.gain] }
    var power: Double { gains.reduce(0) { $0 + $1 * $1 } }

    static func gains(of type: NoiseType) -> [Double] {
        NoiseType.allCases.map { $0 == type ? 1 : 0 }
    }
}

struct NoiseMixTests {
    /// Unrelated noises add up by power, so the squares must keep adding up to 1.
    @Test(arguments: sampleRates)
    func aSwitchKeepsTheSamePowerAndTakesOneSecond(sampleRate: Double) {
        for old in NoiseType.allCases {
            for new in NoiseType.allCases where new != old {
                var mix = NoiseMix(old, sampleRate: sampleRate)
                #expect(mix.gains == NoiseMix.gains(of: old))
                var largestError = 0.0
                for _ in 1..<Int(sampleRate) {
                    mix.move(toward: new)
                    largestError = max(largestError, abs(mix.power - 1))
                }
                #expect(largestError < 1e-12)
                #expect(mix.gains != NoiseMix.gains(of: new), "Not quite there")
                mix.move(toward: new)
                #expect(mix.gains == NoiseMix.gains(of: new), "Exactly the new sound, and nothing else")
                mix.move(toward: new)
                #expect(mix.gains == NoiseMix.gains(of: new), "It stays there")
            }
        }
    }

    /// Every choice of three sounds, with the second switch at several points
    /// in the first. The steps are longer than real ones, to save time.
    @Test func switchingAgainPartwayNeverJumpsOrGetsLouder() {
        let length = 1_000
        // The steepest part of a quarter sine wave.
        let largestAllowedStep = .pi / 2 / Double(length) * 1.000_001
        for first in NoiseType.allCases {
            for second in NoiseType.allCases {
                for third in NoiseType.allCases {
                    for switchPoint in [1, 100, 500, 900, 999] {
                        var mix = NoiseMix(first, sampleRate: Double(length))
                        var previous = mix.gains
                        var largestStep = 0.0
                        var largestPower = 0.0
                        for step in 0..<(switchPoint + length) {
                            mix.move(toward: step < switchPoint ? second : third)
                            let gains = mix.gains
                            for index in gains.indices { largestStep = max(largestStep, abs(gains[index] - previous[index])) }
                            largestPower = max(largestPower, mix.power)
                            previous = gains
                        }
                        #expect(largestStep <= largestAllowedStep)
                        #expect(largestPower <= 1 + 1e-12, "\(first), \(second), \(third)")
                        #expect(mix.gains == NoiseMix.gains(of: third), "One second after the last choice")
                    }
                }
            }
        }
    }
}

struct NoiseSwitchTests {
    private static let pairs: [(Double, NoiseType)] = sampleRates.flatMap { rate in NoiseType.allCases.map { (rate, $0) } }

    /// Goes from each of the other sounds to this one.
    @Test(arguments: pairs)
    func switchesAreSmoothAndLeaveOnlyTheNewSound(sampleRate: Double, new: NoiseType) {
        var endings: [[Float]] = []
        for old in NoiseType.allCases where old != new {
            var switched = NoiseRecorder(sampleRate: sampleRate)
            var unswitched = switched
            _ = switched.record(targets(old), seconds: 1.6)
            _ = unswitched.record(targets(old), seconds: 1.6)

            let after = switched.record(targets(new), seconds: 1)
            let before = unswitched.record(targets(old), seconds: 1)
            for (after, before) in [(after.left, before.left), (after.right, before.right)] {
                var largestExcess = -Double.infinity
                for index in after.indices {
                    let angle = min(1, Double(index + 1) / sampleRate) * .pi / 2
                    // As if both sounds were at the loudest possible sample.
                    let limit = (1 - cos(angle)) + sin(angle)
                    largestExcess = max(largestExcess, abs(Double(after[index] - before[index])) - limit)
                }
                #expect(largestExcess < 0.000_001, "From \(old)")
            }

            let (left, right) = switched.record(targets(new), seconds: 1)
            endings.append(left + right)
            #expect(rms(left) > 0.02 && rms(right) > 0.02)
        }
        // Whatever came before, exactly the same sound is left.
        for ending in endings.dropFirst() {
            #expect(peak(difference(ending, endings[0])) < 0.000_001)
        }
    }

    @Test(arguments: sampleRates)
    func switchingWhilePausedStartsDirectlyOnTheNewSound(sampleRate: Double) {
        for new in NoiseType.allCases where new != .pink {
            var switched = NoiseRecorder(sampleRate: sampleRate)
            _ = switched.record(targets(.pink), seconds: 1)
            _ = switched.record(targets(.pink, playing: false), seconds: 0.6)
            #expect(switched.mixed.generator.isSilent)
            _ = switched.record(targets(new, playing: false), seconds: 0.1)
            // A generator that has never played anything else.
            var direct = NoiseRecorder(sampleRate: sampleRate)
            let (left, right) = switched.record(targets(new), seconds: 2)
            let expected = direct.record(targets(new), seconds: 2)
            #expect(peak(difference(left, expected.left)) < 0.000_001)
            #expect(peak(difference(right, expected.right)) < 0.000_001)
        }
    }

    /// At 0% there's nothing to fade out, so raising the level brings in only the new sound.
    @Test(arguments: sampleRates)
    func switchingAtZeroStartsDirectlyOnTheNewSound(sampleRate: Double) {
        for new in NoiseType.allCases where new != .pink {
            var switched = NoiseRecorder(sampleRate: sampleRate)
            var direct = switched
            _ = switched.record(targets(.pink), seconds: 1.6)
            _ = switched.record(targets(.pink, level: 0), seconds: 0.4)
            _ = direct.record(targets(new, level: 0), seconds: 2)
            let (left, right) = switched.record(targets(new), seconds: 1)
            let expected = direct.record(targets(new), seconds: 1)
            #expect(peak(difference(left, expected.left)) < 0.000_001)
            #expect(peak(difference(right, expected.right)) < 0.000_001)
        }
    }

    /// The noise with a timer must be the noise without one, times the ending's
    /// own fade. So a switch can't make it any louder than the fade allows.
    @Test(arguments: sampleRates, [(SessionEnding.sleep, 30.0), (.wake, 8)])
    func switchingDuringAnEndingFollowsItsFade(sampleRate: Double, ending: (SessionEnding, Double)) {
        let (ending, remaining) = ending
        for (old, new) in [(NoiseType.pink, NoiseType.oceanSurf), (.oceanSwells, .brown), (.white, .pink)] {
            var timed = NoiseRecorder(sampleRate: sampleRate)
            var endless = timed
            timed.timeRemaining = remaining + 2
            _ = timed.record(targets(old, ending: ending), seconds: 2)
            _ = endless.record(targets(old, ending: ending), seconds: 2)

            let faded = timed.record(targets(new, ending: ending), seconds: remaining - 0.1).left
            let steady = endless.record(targets(new, ending: ending), seconds: remaining - 0.1).left
            #expect(!timed.mixed.generator.isSilent, "It doesn't end early")
            var largestError = 0.0
            for index in faded.indices {
                let gain = ending.gain(remaining: remaining - Double(index + 1) / sampleRate)
                largestError = max(largestError, abs(Double(faded[index]) - Double(steady[index]) * gain))
            }
            #expect(largestError < 0.000_001, "From \(old) to \(new)")

            _ = timed.record(targets(new, ending: ending), seconds: 0.2)
            #expect(timed.mixed.generator.isSilent && timed.timeRemaining == 0, "It ends on time")
        }
    }
}
