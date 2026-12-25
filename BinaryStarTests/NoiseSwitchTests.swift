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

/// How the level moves when the sound changes too, as it does with a favorite.
struct NoiseLevelGlideTests {
    private static let pairs: [(NoiseType, NoiseType)] = NoiseType.allCases.flatMap { first in
        NoiseType.allCases.filter { $0.rawValue > first.rawValue }.map { (first, $0) }
    }

    @Test(arguments: sampleRates)
    func pinkAt20ToOceanSwellsAt100AndBackGlidesForOneSecond(sampleRate: Double) {
        var noise = LevelRecorder(sampleRate: sampleRate, .pink, level: 0.2)
        #expect(noise.error(.oceanSwells, level: 1, seconds: 1.5, expected: glide(from: 0.2, to: 1, over: 1)) < 0.000_001)
        #expect(noise.error(.pink, level: 0.2, seconds: 1.5, expected: glide(from: 1, to: 0.2, over: 1)) < 0.000_001)
    }

    @Test(arguments: sampleRates, pairs)
    func everyPairOfSoundsGlidesForOneSecondBothWays(sampleRate: Double, pair: (NoiseType, NoiseType)) {
        var noise = LevelRecorder(sampleRate: sampleRate, pair.0, level: 0.9)
        #expect(noise.error(pair.1, level: 0.3, seconds: 1.1, expected: glide(from: 0.9, to: 0.3, over: 1)) < 0.000_001)
        #expect(noise.error(pair.0, level: 0.9, seconds: 1.1, expected: glide(from: 0.3, to: 0.9, over: 1)) < 0.000_001)
    }

    @Test(arguments: sampleRates)
    func movingOnlyTheSliderTakes50Milliseconds(sampleRate: Double) {
        var noise = LevelRecorder(sampleRate: sampleRate, .pink, level: 0.2)
        #expect(noise.error(.pink, level: 1, seconds: 0.3, expected: glide(from: 0.2, to: 1, over: 0.05)) < 0.000_001)

        // During a switch that left the level alone.
        #expect(noise.error(.oceanSwells, level: 1, seconds: 0.3) { _ in 1 } < 0.000_001)
        #expect(noise.error(.oceanSwells, level: 0.4, seconds: 1, expected: glide(from: 1, to: 0.4, over: 0.05)) < 0.000_001)

        // During a switch that was already gliding the level. The slider takes over.
        #expect(noise.error(.brown, level: 0.9, seconds: 0.4, expected: glide(from: 0.4, to: 0.9, over: 1)) < 0.000_001)
        #expect(noise.error(.brown, level: 0.1, seconds: 1, expected: glide(from: 0.6, to: 0.1, over: 0.05)) < 0.000_001)
    }

    /// Each one carries on from the level that the last one had reached.
    @Test(arguments: sampleRates)
    func anotherFavoritePartwayGlidesFromTheCurrentLevel(sampleRate: Double) {
        var noise = LevelRecorder(sampleRate: sampleRate, .pink, level: 0.2)
        #expect(noise.error(.oceanSwells, level: 1, seconds: 0.5, expected: glide(from: 0.2, to: 1, over: 1)) < 0.000_001)
        #expect(noise.error(.pink, level: 0.2, seconds: 0.25, expected: glide(from: 0.6, to: 0.2, over: 1)) < 0.000_001)
        #expect(noise.error(.white, level: 0.9, seconds: 1.2, expected: glide(from: 0.5, to: 0.9, over: 1)) < 0.000_001)
    }

    @Test(arguments: sampleRates)
    func choosingOnlyASoundLeavesTheLevelAlone(sampleRate: Double) {
        var noise = LevelRecorder(sampleRate: sampleRate, .pink, level: 0.2)
        #expect(noise.error(.oceanSurf, level: 0.2, seconds: 1.2) { _ in 0.2 } < 0.000_001)

        // One that's already gliding keeps going at the same pace.
        let level = glide(from: 0.2, to: 1, over: 1)
        #expect(noise.error(.white, level: 1, seconds: 0.4, expected: level) < 0.000_001)
        #expect(noise.error(.brown, level: 1, seconds: 1.2) { level($0 + 0.4) } < 0.000_001)
    }

    /// Nothing is heard at 0%, so there's no old sound to protect.
    @Test(arguments: sampleRates, NoiseType.allCases)
    func startingFromZeroTakes50Milliseconds(sampleRate: Double, new: NoiseType) {
        var raised = NoiseRecorder(sampleRate: sampleRate)
        _ = raised.record(targets(.pink, level: 0), seconds: 1.6)
        let noise = raised.record(targets(new), seconds: 1.2)
        // The same samples from the start of playback, where the fade-in shapes
        // them instead of the level. Each is multiplied by the other's shape.
        var started = NoiseRecorder(sampleRate: sampleRate)
        let fadingIn = started.record(targets(new), seconds: 1.2)

        let level = glide(from: 0, to: 1, over: 0.05)
        var largestError = 0.0
        for index in noise.left.indices {
            let time = Double(index + 1) / sampleRate
            let fade = time / BinauralGenerator.fadeInDuration
            let gain = fade * fade * (3 - 2 * fade)
            largestError = max(largestError, abs(Double(noise.left[index]) * gain - Double(fadingIn.left[index]) * level(time)))
            largestError = max(largestError, abs(Double(noise.right[index]) * gain - Double(fadingIn.right[index]) * level(time)))
        }
        #expect(rms(noise.left) > 0.02)
        #expect(largestError < 0.000_001)
    }
}

/// A straight line that then stays level, by seconds since the change.
private func glide(from start: Double, to end: Double, over duration: Double) -> (Double) -> Double {
    { time in start + (end - start) * min(1, time / duration) }
}

/// Finds the noise level at every sample, by comparing with a generator that
/// makes the same switches at a steady 100%.
private struct LevelRecorder {
    private let sampleRate: Double
    private var changing: NoiseRecorder
    private var steady: NoiseRecorder

    init(sampleRate: Double, _ type: NoiseType, level: Double) {
        self.sampleRate = sampleRate
        changing = NoiseRecorder(sampleRate: sampleRate)
        steady = changing
        _ = changing.record(targets(type, level: level), seconds: 1.6)
        _ = steady.record(targets(type), seconds: 1.6)
    }

    /// Asks for this sound and level. Returns the largest difference from the
    /// expected level, which is given the seconds since the change.
    mutating func error(
        _ type: NoiseType, level: Double, seconds: Double, expected: (Double) -> Double
    ) -> Double {
        let noise = changing.record(targets(type, level: level), seconds: seconds)
        let full = steady.record(targets(type), seconds: seconds)
        var largest = 0.0
        for index in noise.left.indices {
            let level = expected(Double(index + 1) / sampleRate)
            largest = max(largest, abs(Double(noise.left[index]) - Double(full.left[index]) * level))
            largest = max(largest, abs(Double(noise.right[index]) - Double(full.right[index]) * level))
        }
        return largest
    }
}

struct NoiseControlsTests {
    private func settings(_ type: NoiseType, level: Double) -> Settings {
        var settings = Settings()
        settings.noiseType = type
        settings.noiseLevel = level
        return settings
    }

    /// The generator treats changing both at once differently, so the audio
    /// thread must never see one without the other. This reads as fast as it can
    /// while another thread keeps switching between two favorites.
    @Test(.timeLimit(.minutes(1)))
    func theSoundAndItsLevelAlwaysArriveTogether() {
        let pink = settings(.pink, level: 0.2)
        let swells = settings(.oceanSwells, level: 1)
        let controls = ToneControls(pink)
        let writer = Thread {
            while !Thread.current.isCancelled {
                controls.apply(swells)
                controls.apply(pink)
            }
        }
        writer.start()
        defer { writer.cancel() }

        let command = controls.command
        var last = NoiseType.pink
        var changes = 0
        var halves = 0
        while changes < 20_000 {
            let targets = controls.targets(for: command)
            if targets.noiseLevel != (targets.noiseType == .pink ? 0.2 : 1) { halves += 1 }
            if targets.noiseType != last { changes += 1 }
            last = targets.noiseType
        }
        #expect(halves == 0)
    }

    @Test func everySoundAndLevelArrivesExactly() {
        let controls = ToneControls(Settings())
        for type in NoiseType.allCases {
            for level in [0, .leastNonzeroMagnitude, 0.1 + 0.2, 0.35, 1.0.nextDown, 1] {
                controls.apply(settings(type, level: level))
                let targets = controls.targets(for: controls.command)
                #expect(targets.noiseType == type && targets.noiseLevel == level)
                let first = ToneControls(settings(type, level: level)).targets(for: controls.command)
                #expect(first.noiseType == type && first.noiseLevel == level)
            }
        }
    }
}
