//
//  EaseInAudioTests.swift
//  BinaryStarTests
//

import Foundation
import Testing
@testable import BinaryStar

private let sampleRates = [44_100.0, 48_000.0]

private func pair(_ left: Double, _ right: Double) -> TonePair { TonePair(left: left, right: right) }
private let usual = pair(200, 206)

private func targets(
    _ first: TonePair = usual, _ second: TonePair? = nil, _ third: TonePair? = nil, easesIn: Bool = true,
    ending: SessionEnding = .sleep, noise: Double = 0, isPlaying: Bool = true
) -> ToneTargets {
    ToneTargets(
        tones: first, secondPair: second, thirdPair: third, noiseLevel: noise, ending: ending, easesIn: easesIn,
        isPlaying: isPlaying
    )
}

private extension Recorder {
    /// Sets a session's length, and how much of it has been played.
    mutating func setTimer(_ length: Double, played: Double = 0) {
        generator.sessionLength = length
        generator.timeRemaining = length - played
    }

    /// Records this much more, and returns the frequency in each ear over its last second.
    mutating func measure(_ targets: ToneTargets, after seconds: Double) -> TonePair {
        record(targets, seconds: seconds + 1)
        return pair(
            measuredFrequency(of: left.suffix(Int(sampleRate)), sampleRate: sampleRate),
            measuredFrequency(of: right.suffix(Int(sampleRate)), sampleRate: sampleRate)
        )
    }

    /// Records in short steps, and checks that neither amount ever moves faster
    /// than its whole range in 1.5 seconds, nor both together past 1.
    mutating func recordWhileGliding(_ targets: ToneTargets, seconds: Double) {
        let step = 0.01
        var fastest = 0.0, largestSum = 0.0
        for _ in 0..<Int((seconds / step).rounded()) {
            let before = (generator.wakeAmount, generator.easeInAmount)
            record(targets, seconds: step)
            fastest = max(fastest, abs(generator.wakeAmount - before.0), abs(generator.easeInAmount - before.1))
            largestSum = max(largestSum, generator.wakeAmount + generator.easeInAmount)
        }
        #expect(fastest <= step / 1.5 * 1.001)
        #expect(largestSum <= 1 + 1e-9)
    }
}

/// No step or bend is larger than the fastest wave could make, with room for
/// the play fade and for pairs that fade in and out.
private func expectNoJumps(in recorder: Recorder, highestFrequency: Double) {
    let angle = 2 * .pi * highestFrequency / recorder.sampleRate
    let fade = 0.25 * 1.5 / (BinauralGenerator.fadeOutDuration * recorder.sampleRate)
    for channel in [recorder.left, recorder.right] {
        #expect(largestStep(channel) < (0.25 * angle + fade) * 1.01 + 1 / recorder.sampleRate)
        #expect(largestBend(channel) < 0.25 * angle * angle * 1.5)
    }
}

private func expect(_ measured: TonePair, _ left: Double, _ right: Double, _ comment: Comment? = nil) {
    #expect(abs(measured.left - left) < 0.1, comment)
    #expect(abs(measured.right - right) < 0.1, comment)
}

struct EaseInAudioTests {
    @Test(arguments: sampleRates)
    func eachPointInTheSlideHasItsFrequencies(sampleRate: Double) {
        for (played, right) in [(0.0, 212.0), (75, 211.0625), (150, 209), (225, 206.9375), (300, 206), (400, 206)] {
            var recorder = Recorder(sampleRate: sampleRate)
            // One second around each time, or the very first second.
            let start = max(0, played - 0.5)
            let lead = min(start, 0.5)
            recorder.setTimer(1_200, played: start - lead)
            expect(recorder.measure(targets(), after: lead), 200, right, "\(played) seconds in")
        }
    }

    @Test(arguments: sampleRates)
    func aWholeSlideIsSmooth(sampleRate: Double) {
        var recorder = Recorder(sampleRate: sampleRate)
        recorder.setTimer(600)
        recorder.record(targets(), seconds: 155)
        #expect(largestStep(recorder.left) < 2 * 0.25 * sin(.pi * 200 / sampleRate) * 1.02)
        #expect(largestStep(recorder.right) < 2 * 0.25 * sin(.pi * 212 / sampleRate) * 1.02)

        var beats: [Double] = []
        for second in 0..<155 {
            let window = Int(Double(second) * sampleRate)..<Int(Double(second + 1) * sampleRate)
            let left = measuredFrequency(of: Array(recorder.left[window]), sampleRate: sampleRate)
            let right = measuredFrequency(of: Array(recorder.right[window]), sampleRate: sampleRate)
            #expect(abs(left - 200) < 0.01, "The left ear holds steady")
            #expect(abs(right - (206 + 6 * EaseIn.amount(sessionLength: 600, remaining: 599.5 - Double(second)))) < 0.05)
            beats.append(right - left)
        }
        #expect(abs(beats[0] - 12) < 0.01 && abs(beats[154] - 6) < 0.01)
        #expect(zip(beats, beats.dropFirst()).allSatisfy { $1 < $0 + 0.01 }, "It only ever slows down")
    }

    /// Removes the chosen tones, and nothing at all is left.
    @Test(arguments: sampleRates)
    func afterTheSlideTheTonesAreExactlyTheChosenOnes(sampleRate: Double) {
        var recorder = Recorder(sampleRate: sampleRate)
        recorder.setTimer(1_200, played: 298)
        recorder.record(targets(), seconds: 2.1)
        #expect(recorder.generator.easeInAmount == 0)
        recorder.discard()
        recorder.record(targets(), seconds: 2)
        #expect(largestResidual(afterRemoving: 200, from: recorder.left, sampleRate: sampleRate) < 0.000_001)
        #expect(largestResidual(afterRemoving: 206, from: recorder.right, sampleRate: sampleRate) < 0.000_001)
    }

    /// Works out every sample from the plan alone. An ear with anything else in
    /// it, such as some of the other ear's tones, wouldn't match.
    @Test(arguments: sampleRates, [0.0, 150, 299])
    func threePairsSlideByThemselvesAndTheEarsNeverMix(sampleRate: Double, played: Double) {
        let pairs = [usual, pair(310, 300), pair(500, 530)]
        var recorder = Recorder(sampleRate: sampleRate)
        recorder.setTimer(1_200, played: played)
        recorder.record(targets(pairs[0], pairs[1], pairs[2]), seconds: 4)
        for (channel, ear) in [(recorder.left, \TonePair.left), (recorder.right, \TonePair.right)] {
            var phases = [0.0, 0, 0]
            let starts = [pair(200, 212), pair(310, 298), pair(500, 530)]
            var largestError = 0.0
            for index in channel.indices {
                let time = Double(index + 1) / sampleRate
                let fade = min(1, time / 1.5)
                let progress = min(1, (played + time) / 300)
                let amount = 1 - progress * progress * (3 - 2 * progress)
                let sum = phases.reduce(0) { $0 + sin(2 * .pi * $1) }
                largestError = max(largestError, abs(Double(channel[index]) - sum * 0.25 / 3 * fade * fade * (3 - 2 * fade)))
                for (number, chosen) in pairs.enumerated() {
                    let start = starts[number][keyPath: ear], end = chosen[keyPath: ear]
                    phases[number] += (end + (start - end) * amount) / sampleRate
                }
            }
            #expect(largestError < 0.000_01)
            #expect(peak(channel) > 0.2)
        }
        // In the left ear nothing moves, so its tones can also be measured directly.
        let left = Array(recorder.left.suffix(2 * Int(sampleRate)))
        #expect(largestResidual(afterRemoving: 200, 310, 500, from: left, sampleRate: sampleRate) < 0.000_01)
    }

    // MARK: - Where it must change nothing

    /// Plays the same thing with the switch on and off, and expects every sample to be equal.
    private func expectNoDifference(sampleRate: Double, _ play: (inout Recorder, _ easesIn: Bool) -> Void) {
        var on = Recorder(sampleRate: sampleRate), off = on
        play(&on, true)
        play(&off, false)
        #expect(peak(on.left) > 0.1)
        #expect(on.left == off.left && on.right == off.right)
    }

    @Test(arguments: sampleRates)
    func withoutATimerTheSwitchChangesNothing(sampleRate: Double) {
        expectNoDifference(sampleRate: sampleRate) { recorder, easesIn in
            recorder.record(targets(easesIn: easesIn, noise: 0.2), seconds: 3)
            recorder.record(targets(pair(300, 290), pair(500, 503), easesIn: easesIn, ending: .wake, noise: 0.2), seconds: 2)
            recorder.record(targets(easesIn: easesIn, isPlaying: false), seconds: 0.7)
            recorder.record(targets(easesIn: easesIn), seconds: 2)
        }
    }

    /// Beats of exactly 12 Hz, a faster one, and none at all, from start to end.
    @Test(arguments: sampleRates, [SessionEnding.sleep, .wake])
    func beatsThatAreAlreadyFastNeverMove(sampleRate: Double, ending: SessionEnding) {
        expectNoDifference(sampleRate: sampleRate) { recorder, easesIn in
            // 212.1 - 200.1 is a tiny bit less than 12.
            for pairs in [(pair(200.1, 212.1), pair(300, 270)), (pair(988.5, 976.5), pair(400, 400))] {
                for played in [0.0, 150, 1_190] {
                    recorder.setTimer(1_200, played: played)
                    recorder.record(targets(pairs.0, pairs.1, easesIn: easesIn, ending: ending, noise: 0.2), seconds: 2)
                }
            }
        }
    }

    @Test(arguments: sampleRates)
    func turningItOnAfterThatPeriodChangesNothing(sampleRate: Double) {
        expectNoDifference(sampleRate: sampleRate) { recorder, easesIn in
            recorder.setTimer(600, played: 150)
            recorder.record(targets(easesIn: false), seconds: 2)
            recorder.record(targets(easesIn: easesIn), seconds: 3)
        }
    }

    @Test(arguments: sampleRates)
    func theEndingMakesNoDifferenceToTheSlide(sampleRate: Double) {
        var switched = Recorder(sampleRate: sampleRate), steady = switched
        switched.setTimer(600, played: 60)
        steady.setTimer(600, played: 60)
        for ending in [SessionEnding.sleep, .wake, .sleep] {
            switched.record(targets(ending: ending), seconds: 1.7)
            steady.record(targets(), seconds: 1.7)
        }
        #expect(steady.generator.easeInAmount > 0.4)
        #expect(switched.left == steady.left && switched.right == steady.right)
    }
}

/// What happens when something changes partway through. Each starts in the
/// middle of a 20-minute session's slide, where the right ear is at 209 Hz.
struct EaseInChangeTests {
    private func halfway(_ sampleRate: Double, _ targets: ToneTargets = targets()) -> Recorder {
        var recorder = Recorder(sampleRate: sampleRate)
        recorder.setTimer(1_200, played: 148)
        recorder.record(targets, seconds: 2)
        return recorder
    }

    @Test(arguments: sampleRates)
    func pausingHoldsThePoint(sampleRate: Double) {
        var recorder = halfway(sampleRate)
        #expect(abs(recorder.generator.easeInAmount - 0.5) < 0.000_1)
        let remaining = recorder.generator.timeRemaining
        recorder.record(targets(isPlaying: false), seconds: 5)
        #expect(recorder.generator.isSilent && recorder.generator.timeRemaining == remaining)
        expect(recorder.measure(targets(), after: 0.1), 200, 209, "It carries on from there")
        expect(recorder.measure(targets(), after: 73.5), 200, 206.9375, "And on to the end")
        expectNoJumps(in: recorder, highestFrequency: 212)
    }

    /// Reset, and also what the player does after a session has ended.
    @Test(arguments: sampleRates, [false, true])
    func theNextSessionStartsAtTwelveHertz(sampleRate: Double, afterTheEnd: Bool) {
        var recorder = halfway(sampleRate)
        if afterTheEnd {
            recorder.setTimer(1_200, played: 1_199.5)
            recorder.record(targets(), seconds: 2)
            #expect(recorder.generator.timeRemaining == 0)
        } else {
            recorder.record(targets(isPlaying: false), seconds: 1)
        }
        #expect(recorder.generator.isSilent)
        recorder.setTimer(1_200)
        recorder.discard()
        // From the first moment, without gliding there.
        expect(recorder.measure(targets(), after: 0), 200, 212)
        expect(recorder.measure(targets(), after: 0), 200, 212)
        expectNoJumps(in: recorder, highestFrequency: 212)
    }

    /// To a slower beat, a right ear that's lower, a high pair whose left ear
    /// moves, one that doesn't move, and one with no beat.
    @Test(arguments: sampleRates, [
        (pair(210, 214), pair(210, 218)), (pair(300, 290), pair(300, 289)), (pair(990, 995), pair(986.5, 995)),
        (pair(100, 120), pair(100, 120)), (pair(150, 150), pair(150, 150)),
    ])
    func newTonesGlideToTheSamePoint(sampleRate: Double, tones: (new: TonePair, live: TonePair)) {
        var recorder = halfway(sampleRate)
        // The usual 50 ms, and then one second of sound.
        let measured = recorder.measure(targets(tones.new), after: 0.05)
        expect(measured, tones.live.left, tones.live.right)
        expectNoJumps(in: recorder, highestFrequency: 995)
    }

    @Test(arguments: sampleRates)
    func aNewPairFadesInAtItsOwnPoint(sampleRate: Double) {
        var recorder = halfway(sampleRate), single = recorder
        recorder.record(targets(usual, pair(300, 304)), seconds: 4)
        single.record(targets(), seconds: 4)
        // Takes away the first pair, and undoes the fade, which leaves the new tone alone.
        let start = Int(2 * sampleRate)
        func newTone(_ ear: [Float], _ alone: [Float], from first: Double) -> Double {
            let window = Int(first * sampleRate)..<Int((first + 1) * sampleRate)
            let tone = window.map { index in
                let weight = sCurve(min(1, Double(index + 1) / (1.5 * sampleRate)))
                return Float((Double(ear[start + index]) * (1 + weight) - Double(alone[start + index])) / (0.25 * weight))
            }
            return measuredFrequency(of: tone, sampleRate: sampleRate)
        }
        // Halfway from 312 to 304, both early in its fade and after it.
        for first in [0.05, 3] {
            #expect(abs(newTone(recorder.left, single.left, from: first) - 300) < 0.1)
            #expect(abs(newTone(recorder.right, single.right, from: first) - 308) < 0.15)
        }
        expectNoJumps(in: recorder, highestFrequency: 312)
    }

    @Test(arguments: sampleRates)
    func turningItOffGlidesToTheSettings(sampleRate: Double) {
        var recorder = halfway(sampleRate)
        recorder.recordWhileGliding(targets(easesIn: false), seconds: 0.3)
        #expect(recorder.generator.easeInAmount > 0.25, "Not all at once")
        recorder.recordWhileGliding(targets(easesIn: false), seconds: 1.2)
        #expect(recorder.generator.easeInAmount == 0)
        expect(recorder.measure(targets(easesIn: false), after: 0), 200, 206)

        // And back on again.
        recorder.recordWhileGliding(targets(), seconds: 1.5)
        expect(recorder.measure(targets(), after: 0), 200, 206 + 6 * EaseIn.amount(sessionLength: 1_200, remaining: 1_045.5))
        expectNoJumps(in: recorder, highestFrequency: 212)
    }

    /// To another length, and to Off.
    @Test(arguments: sampleRates, [600.0, 3_600, .infinity])
    func anotherTimerGlidesToItsOwnStart(sampleRate: Double, length: Double) {
        var recorder = halfway(sampleRate)
        recorder.setTimer(length)
        recorder.recordWhileGliding(targets(), seconds: 1.5)
        expect(recorder.measure(targets(), after: 0), 200, length.isFinite ? 212 : 206)
        #expect(length.isFinite ? recorder.generator.easeInAmount > 0.999 : recorder.generator.easeInAmount == 0)
        // Then the new slide goes on, or there's none.
        recorder.record(targets(), seconds: 20)
        let played = 22.5 + 0.5
        let expected = length.isFinite ? 206 + 6 * EaseIn.amount(sessionLength: length, remaining: length - played) : 206
        expect(recorder.measure(targets(), after: 0), 200, expected)
        expectNoJumps(in: recorder, highestFrequency: 212)
    }

    /// In the middle of a Wake ramp, near its end, and in its final fade, also
    /// for a pair whose right ear goes up for one and whose left goes down for the other.
    @Test(arguments: sampleRates, [95.0, 20, 6])
    func restartingDuringAWakeRampGlidesToTwelveHertz(sampleRate: Double, remaining: Double) {
        for chosen in [usual, pair(986, 990)] {
            var recorder = Recorder(sampleRate: sampleRate)
            let settings = targets(chosen, ending: .wake)
            recorder.setTimer(1_200, played: 1_200 - remaining - 2)
            recorder.record(settings, seconds: 2)
            #expect(recorder.generator.wakeAmount > 0.49 && recorder.generator.easeInAmount == 0)
            recorder.setTimer(600)
            recorder.recordWhileGliding(settings, seconds: 1.51)
            #expect(recorder.generator.wakeAmount == 0 && recorder.generator.easeInAmount > 0.999)
            #expect(abs(peak(recorder.left.suffix(4_800)) / 0.25 - 1) < 0.001, "Back at full volume")
            expect(recorder.measure(settings, after: 0), chosen.left, chosen.left + 12)
            expectNoJumps(in: recorder, highestFrequency: chosen == usual ? 216 : 1_000)
        }
    }
}
