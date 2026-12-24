//
//  SessionEndingTests.swift
//  BinaryStarTests
//

import Foundation
import Testing
@testable import BinaryStar

private let sampleRates = [44_100.0, 48_000.0]

private func targets(_ ending: SessionEnding, left: Double = 200, right: Double = 206) -> ToneTargets {
    ToneTargets(tones: TonePair(left: left, right: right), noiseLevel: 0, ending: ending, isPlaying: true)
}

struct EndingCurveTests {
    @Test(arguments: [(.infinity, 1.0), (600, 1), (120, 1), (60, 0.25), (12, 0.01), (0, 0)])
    func sleepFadesOverTheLastTwoMinutes(remaining: Double, gain: Double) {
        #expect(abs(SessionEnding.sleep.gain(remaining: remaining) - gain) < 1e-12)
        #expect(SessionEnding.sleep.wakeAmount(remaining: remaining) == 0)
    }

    @Test(arguments: [(.infinity, 1.0, 0.0), (180, 1, 0), (95, 1, 0.5), (10, 1, 1), (5, 0.25, 1), (0, 0, 1)])
    func wakeWidensTheBeatAndThenFades(remaining: Double, gain: Double, amount: Double) {
        #expect(abs(SessionEnding.wake.gain(remaining: remaining) - gain) < 1e-12)
        #expect(abs(SessionEnding.wake.wakeAmount(remaining: remaining) - amount) < 1e-12)
    }

    @Test(arguments: [
        ((200.0, 206.0), (200.0, 216.0), "The right moves further up"),
        ((206, 200), (206, 190), "The right moves further down"),
        ((200, 200), (200, 216), "With no beat, the right moves up"),
        ((990, 995), (979, 995), "Too high, so the left moves down"),
        ((45, 42), (58, 42), "Too low, so the left moves up"),
        ((1_000, 1_000), (984, 1_000), "At the very top"),
        ((40, 40), (40, 56), "At the very bottom"),
        ((984, 990), (984, 1_000), "Just fits"),
        ((200, 216), (200, 216), "Already 16 Hz"),
        ((200, 240), (200, 240), "Already above 16 Hz"),
        ((240, 200), (240, 200), "Already above 16 Hz, the other way"),
    ] as [((Double, Double), (Double, Double), String)])
    func wakeMovesTheCorrectEar(start: (Double, Double), end: (Double, Double), reason: String) {
        let result = TonePair(left: start.0, right: start.1).atWake
        #expect(result == TonePair(left: end.0, right: end.1), "\(reason)")
    }

    @Test func wakeNeverLeavesTheRangeOrFlipsDirection() {
        for left in stride(from: 40.0, through: 1_000, by: 1) {
            for difference in stride(from: -20.0, through: 20, by: 0.5) where Frequency.range.contains(left + difference) {
                let start = TonePair(left: left, right: left + difference)
                let end = start.atWake
                #expect(Frequency.range.contains(end.left) && Frequency.range.contains(end.right))
                #expect(abs(end.right - end.left) == max(16, abs(difference)))
                #expect((end.right < end.left) == (difference < 0))
                #expect(end.left == start.left || end.right == start.right)
            }
        }
    }
}

struct EndingAudioTests {
    /// Real rendered audio, starting just before each ending begins.
    @Test(arguments: sampleRates)
    func sleepReachesTheRightLevelsAndStopsOnTime(sampleRate: Double) {
        var recorder = Recorder(sampleRate: sampleRate)
        recorder.generator.timeRemaining = 125
        recorder.record(targets(.sleep), seconds: 124.9)
        #expect(!recorder.generator.isSilent)
        recorder.record(targets(.sleep), seconds: 1)
        #expect(recorder.generator.isSilent && recorder.generator.timeRemaining == 0)

        let levels = levels(recorder.left, every: 0.1, sampleRate: sampleRate)
        for (remaining, gain) in [(121.0, 1.0), (90, 0.5625), (60, 0.25), (30, 0.0625), (12, 0.01)] {
            let level = levels[Int((125 - remaining) * 10)]
            #expect(abs(level / 0.25 - gain) < 0.01, "\(remaining) seconds left")
        }
        #expect(levels.last == 0)
        #expect(abs(measuredFrequency(of: Array(recorder.right.prefix(Int(60 * sampleRate))), sampleRate: sampleRate) - 206) < 0.1)
        #expect(largestStep(recorder.left) < 2 * 0.25 * sin(.pi * 206 / sampleRate) * 1.02)
    }

    @Test(arguments: sampleRates)
    func wakeReachesTheRightBeatsAndLevels(sampleRate: Double) {
        var recorder = Recorder(sampleRate: sampleRate)
        recorder.generator.timeRemaining = 185
        recorder.record(targets(.wake), seconds: 186)
        #expect(recorder.generator.isSilent)

        func beat(remaining: Double) -> (left: Double, right: Double) {
            let start = Int((185 - remaining - 0.5) * sampleRate)
            let window = start..<(start + Int(sampleRate))
            return (
                measuredFrequency(of: Array(recorder.left[window]), sampleRate: sampleRate),
                measuredFrequency(of: Array(recorder.right[window]), sampleRate: sampleRate)
            )
        }
        for (remaining, right) in [(182.0, 206.0), (95, 211), (52.5, 214.4375), (9, 216)] {
            let measured = beat(remaining: remaining)
            #expect(abs(measured.left - 200) < 0.1, "The left ear holds steady")
            #expect(abs(measured.right - right) < 0.1, "\(remaining) seconds left")
        }

        let levels = levels(recorder.right, every: 0.1, sampleRate: sampleRate)
        #expect(abs(levels[1_740] / 0.25 - 1) < 0.01, "Full level until the last 10 seconds")
        #expect(abs(levels[1_800] / 0.25 - 0.25) < 0.02, "A quarter with 5 seconds left")
        #expect(levels.last == 0)
        #expect(largestStep(recorder.right) < 2 * 0.25 * sin(.pi * 216 / sampleRate) * 1.02)
    }

    @Test(arguments: [(990.0, 995.0, 979.0, 995.0), (200, 240, 200, 240)])
    func wakeHandlesTheSpecialCasesInRealAudio(left: Double, right: Double, endLeft: Double, endRight: Double) {
        var recorder = Recorder(sampleRate: 48_000)
        recorder.generator.timeRemaining = 13
        recorder.record(targets(.wake, left: left, right: right), seconds: 2)
        recorder.discard()
        recorder.record(targets(.wake, left: left, right: right), seconds: 2)
        #expect(abs(measuredFrequency(of: recorder.left, sampleRate: 48_000) - endLeft) < 0.1)
        #expect(abs(measuredFrequency(of: recorder.right, sampleRate: 48_000) - endRight) < 0.1)
    }

    /// The timer, or the ending, changes in the middle of an ending.
    @Test(arguments: [(SessionEnding.sleep, 20.0, SessionEnding.sleep, 600.0), (.wake, 12, .wake, 600),
                      (.wake, 12, .wake, .infinity), (.sleep, 20, .wake, 600), (.wake, 3, .sleep, 600)])
    func changingTheTimerDuringAnEndingGlidesBack(
        from ending: SessionEnding, remaining: Double, to newEnding: SessionEnding, newRemaining: Double
    ) {
        let sampleRate = 48_000.0
        var recorder = Recorder(sampleRate: sampleRate)
        recorder.generator.timeRemaining = remaining + 2
        recorder.record(targets(ending), seconds: 2)
        let gainBefore = ending.gain(remaining: remaining)
        let amountBefore = ending.wakeAmount(remaining: remaining)

        recorder.generator.timeRemaining = newRemaining
        recorder.record(targets(newEnding), seconds: 0.2)
        // A fifth of a second in, neither has moved more than 0.2 / 1.5 of its range.
        let level = peak(recorder.left.suffix(480)) / 0.25
        #expect(level - gainBefore < 0.14)
        #expect(amountBefore - recorder.generator.wakeAmount < 0.14)

        recorder.record(targets(newEnding), seconds: 1.4)
        #expect(recorder.generator.wakeAmount == 0)
        #expect(abs(peak(recorder.left.suffix(480)) / 0.25 - 1) < 0.001)
        for channel in [recorder.left, recorder.right] {
            #expect(largestStep(channel) < 2 * 0.25 * sin(.pi * 216 / sampleRate) * 1.05)
            #expect(largestBend(channel) < 0.25 * pow(2 * .pi * 216 / sampleRate, 2) * 1.5)
        }

        recorder.discard()
        recorder.record(targets(newEnding), seconds: 2)
        #expect(abs(measuredFrequency(of: recorder.right, sampleRate: sampleRate) - 206) < 0.1)
    }

    /// Where a favorite might go from 200 and 206 Hz: to a slower beat, to a
    /// right ear lower than the left, and to a beat that's already above 16 Hz.
    private static let favorites = [(100.0, 104.0), (400, 390), (300, 340)]

    /// Switches both tones at once, with this many seconds left, and lets the session end.
    private func switchTones(
        to pair: (Double, Double), during ending: SessionEnding, remaining: Double, sampleRate: Double
    ) -> Recorder {
        var recorder = Recorder(sampleRate: sampleRate)
        let new = targets(ending, left: pair.0, right: pair.1)
        // Two seconds is long enough for the usual fade-in to finish.
        recorder.generator.timeRemaining = remaining + 2
        recorder.record(targets(ending), seconds: 2)
        recorder.record(new, seconds: remaining - 0.1)
        #expect(!recorder.generator.isSilent, "It doesn't end early")
        recorder.record(new, seconds: 0.2)
        #expect(recorder.generator.isSilent && recorder.generator.timeRemaining == 0, "It ends on time")

        // No step is larger than the fastest and loudest wave in the recording could make.
        let start = targets(ending).tones
        let gain = ending.gain(remaining: remaining + 2)
        for (channel, ear) in [(recorder.left, \TonePair.left), (recorder.right, \TonePair.right)] {
            let highest = [start, start.atWake, new.tones, new.tones.atWake].map { $0[keyPath: ear] }.max()!
            #expect(largestStep(channel) < 2 * 0.25 * gain * sin(.pi * highest / sampleRate) * 1.02)
        }
        return recorder
    }

    @Test(arguments: sampleRates, favorites)
    func switchingBothTonesDuringSleepKeepsFading(sampleRate: Double, pair: (Double, Double)) {
        let recorder = switchTones(to: pair, during: .sleep, remaining: 30, sampleRate: sampleRate)
        for (channel, frequency) in [(recorder.left, pair.0), (recorder.right, pair.1)] {
            // From just before the switch, once the fade-in is over.
            let levels = Array(levels(channel, every: 0.1, sampleRate: sampleRate)[19...])
            #expect(abs(levels[1] / 0.25 - SessionEnding.sleep.gain(remaining: 30)) < 0.001, "The same volume as before")
            for (earlier, later) in zip(levels, levels.dropFirst()) {
                #expect(later < earlier + 0.000_05, "The volume never rises")
            }
            let window = Array(channel[Int(2.1 * sampleRate)..<Int(4.1 * sampleRate)])
            #expect(abs(measuredFrequency(of: window, sampleRate: sampleRate) - frequency) < 0.1)
        }
    }

    @Test(arguments: sampleRates, favorites)
    func switchingBothTonesDuringWakeCarriesOnToTheWakeBeat(sampleRate: Double, pair: (Double, Double)) {
        let recorder = switchTones(to: pair, during: .wake, remaining: 60, sampleRate: sampleRate)
        let tones = TonePair(left: pair.0, right: pair.1)
        // One second of sound around each time: just after the switch, and once the ramp is over.
        for remaining in [59.0, 9] {
            let start = Int((62 - remaining - 0.5) * sampleRate)
            let window = start..<(start + Int(sampleRate))
            let expected = tones.moved(toWakeBy: SessionEnding.wake.wakeAmount(remaining: remaining))
            let left = measuredFrequency(of: Array(recorder.left[window]), sampleRate: sampleRate)
            let right = measuredFrequency(of: Array(recorder.right[window]), sampleRate: sampleRate)
            #expect(abs(left - expected.left) < 0.1, "\(remaining) seconds left")
            #expect(abs(right - expected.right) < 0.1, "\(remaining) seconds left")
        }
    }

    @Test func pausingHoldsTheTimerAndResumingKeepsTheFade() {
        var recorder = Recorder(sampleRate: 48_000)
        recorder.generator.timeRemaining = 62
        recorder.record(targets(.sleep), seconds: 2)
        var paused = targets(.sleep)
        paused.isPlaying = false
        recorder.record(paused, seconds: 5)
        #expect(abs(recorder.generator.timeRemaining - 60) < 0.0001)

        recorder.record(targets(.sleep), seconds: 1.6)
        #expect(abs(peak(recorder.left.suffix(480)) / 0.25 - SessionEnding.sleep.gain(remaining: 58.4)) < 0.005)
    }
}
