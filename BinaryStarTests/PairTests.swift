//
//  PairTests.swift
//  BinaryStarTests
//

import Foundation
import Testing
@testable import BinaryStar

private let sampleRates = [44_100.0, 48_000.0]

private let first = TonePair(left: 200, right: 206)
private let second = TonePair(left: 300, right: 310)
private let third = TonePair(left: 500, right: 504)

private func targets(
    _ first: TonePair = first, _ second: TonePair? = nil, _ third: TonePair? = nil,
    noise: Double = 0, type: NoiseType = .pink, ending: SessionEnding = .sleep
) -> ToneTargets {
    ToneTargets(
        tones: first, secondPair: second, thirdPair: third, noiseLevel: noise, noiseType: type, ending: ending,
        isPlaying: true
    )
}

extension ToneControls {
    /// What the audio thread would get while playing.
    var playingTargets: ToneTargets {
        send(.play)
        return targets(for: command)
    }
}

/// A weight's value this many seconds after its fade began.
private func weight(after seconds: Double) -> Double {
    let position = min(1, max(0, seconds / 1.5))
    return position * position * (3 - 2 * position)
}

struct PairMixTests {
    @Test(arguments: sampleRates)
    func aPairFadesOverOneAndAHalfSeconds(sampleRate: Double) {
        let length = Int(1.5 * sampleRate)
        var mix = PairMix(sampleRate: sampleRate)
        #expect(mix.levels.first == 0.25 && mix.levels.second == 0 && mix.levels.third == 0)
        var largestError = 0.0
        for index in 1..<length {
            mix.move(second: true, third: false)
            largestError = max(largestError, abs(mix.second.weight - weight(after: Double(index) / sampleRate)))
        }
        #expect(largestError < 1e-12)
        #expect(mix.second.weight < 1, "Not quite there")
        mix.move(second: true, third: false)
        #expect(mix.second.weight == 1 && mix.third.weight == 0)
        #expect(mix.levels.first == 0.125 && mix.levels.second == 0.125 && mix.levels.third == 0)

        for _ in 1..<length { mix.move(second: false, third: false) }
        #expect(mix.second.weight > 0)
        mix.move(second: false, third: false)
        #expect(mix.second.weight == 0 && mix.levels.first == 0.25, "Exactly as it began")
    }

    /// Switches both pairs at many different moments, far faster than they can fade.
    @Test func theLevelsAlwaysAddUpAndNeverJump() {
        let sampleRate = 48_000.0
        var mix = PairMix(sampleRate: sampleRate)
        var random = SystemRandomNumberGenerator()
        var isOn = (second: true, third: true)
        var largestError = 0.0
        var largestStep = 0.0
        for _ in 0..<400_000 {
            if Int.random(in: 0..<3_000, using: &random) == 0 { isOn.second.toggle() }
            if Int.random(in: 0..<7_000, using: &random) == 0 { isOn.third.toggle() }
            let before = (mix.second.weight, mix.third.weight)
            mix.move(second: isOn.second, third: isOn.third)
            let levels = mix.levels
            largestError = max(largestError, abs(levels.first + levels.second + levels.third - 0.25))
            largestStep = max(largestStep, abs(mix.second.weight - before.0), abs(mix.third.weight - before.1))
        }
        #expect(largestError < 1e-15)
        // The steepest part of the curve moves by 1.5 times the average.
        #expect(largestStep <= 1.5 / (1.5 * sampleRate) * 1.000_1)
    }
}

struct PairToneTests {
    @Test(arguments: sampleRates)
    func eachEarHasExactlyItsOwnThreeTones(sampleRate: Double) {
        var recorder = Recorder(sampleRate: sampleRate)
        recorder.record(targets(first, second, third), seconds: 2)
        recorder.discard()
        recorder.record(targets(first, second, third), seconds: 2)
        for (ear, own, other) in [(recorder.left, [200.0, 300, 500], [206.0, 310, 504]),
                                  (recorder.right, [206, 310, 504], [200, 300, 500])] {
            for tone in own {
                #expect(abs(amplitude(of: tone, in: ear, sampleRate: sampleRate) - 0.25 / 3) < 0.0001)
                #expect(abs(frequency(near: tone, in: ear, sampleRate: sampleRate) - tone) < 0.1)
            }
            for tone in other {
                #expect(amplitude(of: tone, in: ear, sampleRate: sampleRate) < 0.000_001)
            }
            #expect(largestResidual(afterRemoving: own[0], own[1], own[2], from: ear, sampleRate: sampleRate) < 0.000_001)
        }
    }

    /// The second pair only, and then the third only.
    @Test(arguments: sampleRates, [false, true])
    func twoPairsShareTheLevelEqually(sampleRate: Double, isThird: Bool) {
        let settings = isThird ? targets(first, nil, third) : targets(first, second)
        let extra = isThird ? third : second
        var recorder = Recorder(sampleRate: sampleRate)
        recorder.record(settings, seconds: 2)
        recorder.discard()
        recorder.record(settings, seconds: 2)
        for (ear, own, other) in [(recorder.left, [200, extra.left], [206, extra.right]),
                                  (recorder.right, [206, extra.right], [200, extra.left])] {
            for tone in own {
                #expect(abs(amplitude(of: tone, in: ear, sampleRate: sampleRate) - 0.125) < 0.0001)
                #expect(abs(frequency(near: tone, in: ear, sampleRate: sampleRate) - tone) < 0.1)
            }
            for tone in other {
                #expect(amplitude(of: tone, in: ear, sampleRate: sampleRate) < 0.000_001)
            }
            #expect(largestResidual(afterRemoving: own[0], own[1], from: ear, sampleRate: sampleRate) < 0.000_001)
        }
    }

    /// Settings that aren't whole numbers, which also shows that the
    /// measurement would notice a wrong frequency.
    @Test(arguments: sampleRates)
    func everyToneHasItsRequestedFrequency(sampleRate: Double) {
        let settings = targets(
            TonePair(left: 200.3, right: 206.2), TonePair(left: 412.6, right: 401.8), TonePair(left: 799.7, right: 830.4)
        )
        var recorder = Recorder(sampleRate: sampleRate)
        recorder.record(settings, seconds: 2)
        recorder.discard()
        recorder.record(settings, seconds: 2)
        for pair in [settings.tones, settings.secondPair!, settings.thirdPair!] {
            for (ear, tone) in [(recorder.left, pair.left), (recorder.right, pair.right)] {
                #expect(abs(frequency(near: tone.rounded(), in: ear, sampleRate: sampleRate) - tone) < 0.01)
            }
        }
    }

    /// Three equal pairs that began together stay in step, so their peaks meet.
    /// That's the loudest that tones can ever be.
    @Test(arguments: sampleRates, NoiseType.allCases)
    func threePairsWithFullNoiseNeverClip(sampleRate: Double, type: NoiseType) {
        let pair = TonePair(left: 1_000, right: 40)
        var recorder = Recorder(sampleRate: sampleRate, waveSeed: 3)
        recorder.record(targets(pair, pair, pair), seconds: 1.6)
        #expect(abs(peak(recorder.left.suffix(4_800)) - 0.25) < 0.000_1 && peak(recorder.left) < 0.250_001)
        recorder.discard()
        recorder.record(targets(pair, pair, pair, noise: 1, type: type), seconds: 25)
        #expect(peak(recorder.left) > 0.3 && peak(recorder.right) > 0.3)
        #expect(peak(recorder.left) <= 0.950_001 && peak(recorder.right) <= 0.950_001)
    }

    /// Goes to every noise from the one before it, with the pairs and the level changing too.
    @Test(arguments: sampleRates)
    func favoritesThatChangeEverythingNeverClip(sampleRate: Double) {
        let pair = TonePair(left: 1_000, right: 40)
        var recorder = Recorder(sampleRate: sampleRate, waveSeed: 3)
        recorder.record(targets(pair, pair, pair, noise: 1, type: .oceanSurf), seconds: 1.6)
        for seconds in [1.6, 0.4] {
            for (index, type) in (NoiseType.allCases + NoiseType.allCases.reversed()).enumerated() {
                let isLoud = index.isMultiple(of: 2)
                recorder.record(targets(pair, isLoud ? pair : nil, isLoud ? nil : pair, noise: isLoud ? 1 : 0.6, type: type), seconds: seconds)
                recorder.record(targets(pair, pair, pair, noise: 1, type: type), seconds: seconds)
            }
        }
        #expect(peak(recorder.left) <= 0.950_001 && peak(recorder.right) <= 0.950_001)
    }
}

struct PairFadeTests {
    /// Three equal pairs in step make one tone, whose level is all of theirs
    /// added up. So the output mustn't change at all as two of them come and go.
    @Test(arguments: sampleRates)
    func theLevelsInEachEarAddUpAtEveryMoment(sampleRate: Double) {
        var layered = Recorder(sampleRate: sampleRate)
        var single = Recorder(sampleRate: sampleRate)
        layered.record(targets(first, first, first), seconds: 1.6)
        single.record(targets(first), seconds: 1.6)
        // Never long enough to fade out completely, which would stop a pair and
        // put it out of step.
        for (isSecondOn, isThirdOn, seconds) in [(false, true, 0.9), (true, false, 0.7), (false, false, 0.5), (true, true, 0.03),
                                                 (false, true, 0.4), (true, true, 1.6), (false, false, 1.4)] {
            layered.record(targets(first, isSecondOn ? first : nil, isThirdOn ? first : nil), seconds: seconds)
            single.record(targets(first), seconds: seconds)
        }
        #expect(peak(difference(layered.left, single.left)) < 0.000_001)
        #expect(peak(difference(layered.right, single.right)) < 0.000_001)
    }

    /// Compares every sample with what the fade should give.
    @Test(arguments: sampleRates)
    func aPairEasesInWhileTheFirstMakesRoom(sampleRate: Double) {
        var switched = Recorder(sampleRate: sampleRate)
        var single = Recorder(sampleRate: sampleRate)
        for seconds in [1.6, 2.0] {
            switched.discard()
            single.discard()
            switched.record(targets(first, seconds == 2 ? second : nil), seconds: seconds)
            single.record(targets(first), seconds: seconds)
        }
        for (ear, alone, tone) in [(switched.left, single.left, second.left), (switched.right, single.right, second.right)] {
            var largestError = 0.0
            for index in ear.indices {
                let weight = weight(after: Double(index + 1) / sampleRate)
                let extra = 0.25 * sin(2 * .pi * tone * Double(index) / sampleRate)
                let expected = (Double(alone[index]) + extra * weight) / (1 + weight)
                largestError = max(largestError, abs(Double(ear[index]) - expected))
            }
            #expect(largestError < 0.000_001)
        }
    }

    /// The chosen pairs are all there from the first sample, under the play fade.
    @Test(arguments: sampleRates)
    func playingStartsDirectlyWithTheChosenPairs(sampleRate: Double) {
        var recorder = Recorder(sampleRate: sampleRate)
        recorder.record(targets(), seconds: 1.6)
        var paused = targets()
        paused.isPlaying = false
        recorder.record(paused, seconds: 0.6)
        #expect(recorder.generator.isSilent)
        recorder.discard()
        recorder.record(targets(first, second, third), seconds: 0.5)
        // An eighth of a second from the end, the play fade is far from done.
        let window = Array(recorder.left.suffix(Int(sampleRate / 10)))
        let levels = [200.0, 300, 500].map { amplitude(of: $0, in: window, sampleRate: sampleRate) }
        #expect(levels[0] > 0.01 && levels[0] < 0.05)
        #expect(abs(levels[1] / levels[0] - 1) < 0.02 && abs(levels[2] / levels[0] - 1) < 0.02)
    }

    /// Takes away the first pair, and measures the second from its first moments.
    @Test(arguments: sampleRates)
    func aPairThatChangedWhileOffStartsAtItsNewFrequency(sampleRate: Double) {
        var recorder = Recorder(sampleRate: sampleRate)
        var single = Recorder(sampleRate: sampleRate)
        recorder.record(targets(first, second), seconds: 1.6)
        recorder.record(targets(first), seconds: 1.6)
        single.record(targets(first), seconds: 3.2)
        recorder.discard()
        single.discard()
        recorder.record(targets(first, TonePair(left: 700, right: 720)), seconds: 0.2)
        single.record(targets(first), seconds: 0.2)
        for (ear, alone, tone) in [(recorder.left, single.left, 700.0), (recorder.right, single.right, 720)] {
            // A tenth of a second, starting once the pair is loud enough to measure.
            let window = Int(0.01 * sampleRate)..<Int(0.11 * sampleRate)
            let extra = window.map { index in
                let weight = weight(after: Double(index + 1) / sampleRate)
                return Float((Double(ear[index]) * (1 + weight) - Double(alone[index])) / (0.25 * weight))
            }
            #expect(abs(amplitude(of: tone, in: extra, sampleRate: sampleRate) - 1) < 0.01)
            #expect(largestResidual(afterRemoving: tone, from: extra, sampleRate: sampleRate) < 0.02, "It doesn't slide there")
        }
    }

    /// While it can be heard, a pair glides to new frequencies like the first one does.
    @Test(arguments: sampleRates)
    func aPairThatIsOnGlidesInFiftyMilliseconds(sampleRate: Double) {
        var recorder = Recorder(sampleRate: sampleRate)
        recorder.record(targets(first, second), seconds: 2)
        recorder.record(targets(first, third), seconds: 0.05)
        recorder.discard()
        recorder.record(targets(first, third), seconds: 1)
        #expect(largestResidual(afterRemoving: 200, 500, from: recorder.left, sampleRate: sampleRate) < 0.000_001)
        #expect(largestResidual(afterRemoving: 206, 504, from: recorder.right, sampleRate: sampleRate) < 0.000_001)
    }

    /// The noise has its own second-long switch, which the pairs don't touch.
    @Test(arguments: sampleRates)
    func pairsAndNoiseFadeSeparately(sampleRate: Double) {
        var layered = NoiseRecorder(sampleRate: sampleRate)
        var single = NoiseRecorder(sampleRate: sampleRate)
        _ = layered.record(targets(noise: 0.2), seconds: 1.6)
        _ = single.record(targets(noise: 0.2), seconds: 1.6)
        for (isLayered, type, level) in [(true, NoiseType.oceanSwells, 1.0), (false, .brown, 0.3)] {
            let extra = isLayered ? (second, third) : (nil, nil)
            let one = layered.record(targets(first, extra.0, extra.1, noise: level, type: type), seconds: 1.2)
            let other = single.record(targets(noise: level, type: type), seconds: 1.2)
            #expect(rms(one.left) > 0.01)
            #expect(peak(difference(one.left, other.left)) < 0.000_001 && peak(difference(one.right, other.right)) < 0.000_001)
        }
    }
}

struct PairEndingTests {
    @Test(arguments: sampleRates)
    func wakeWidensEveryPairByItself(sampleRate: Double) {
        let settings = targets(first, TonePair(left: 300, right: 290), TonePair(left: 500, right: 530), ending: .wake)
        var recorder = Recorder(sampleRate: sampleRate)
        recorder.generator.timeRemaining = 13
        // The beats arrive when the last 10 seconds begin.
        recorder.record(settings, seconds: 3.1)
        recorder.discard()
        recorder.record(settings, seconds: 2)
        for (ear, tones) in [(recorder.left, [200.0, 300, 500]), (recorder.right, [216, 284, 530])] {
            let loudest = amplitude(of: tones[0], in: ear, sampleRate: sampleRate)
            #expect(loudest > 0.05)
            for tone in tones {
                #expect(abs(amplitude(of: tone, in: ear, sampleRate: sampleRate) / loudest - 1) < 0.01)
                #expect(abs(frequency(near: tone, in: ear, sampleRate: sampleRate) - tone) < 0.1)
            }
        }
    }

    /// Switches the second pair on and then off, and the third off and then on,
    /// in the middle of an ending.
    @Test(arguments: sampleRates, [(SessionEnding.sleep, 30.0), (.wake, 60)])
    func switchingPairsDuringAnEndingIsSmoothAndOnTime(sampleRate: Double, ending: (SessionEnding, Double)) {
        let (ending, remaining) = ending
        var recorder = Recorder(sampleRate: sampleRate)
        recorder.generator.timeRemaining = remaining + 2
        recorder.record(targets(first, nil, third, ending: ending), seconds: 2)
        recorder.record(targets(first, second, nil, ending: ending), seconds: 3)
        recorder.record(targets(first, nil, third, ending: ending), seconds: 0.4)
        recorder.record(targets(first, second, third, ending: ending), seconds: remaining - 3.5)
        #expect(!recorder.generator.isSilent, "It doesn't end early")
        recorder.record(targets(first, second, third, ending: ending), seconds: 0.2)
        #expect(recorder.generator.isSilent && recorder.generator.timeRemaining == 0, "It ends on time")

        let highest = ending == .wake ? 516.0 : 504
        for channel in [recorder.left, recorder.right] {
            let limit = 2 * 0.25 * sin(.pi * highest / sampleRate) * 1.02 + 1 / sampleRate
            #expect(largestStep(channel) < limit)
            var largestExcess = -Double.infinity
            for index in channel.indices {
                let fade = ending.gain(remaining: remaining + 2 - Double(index + 1) / sampleRate)
                largestExcess = max(largestExcess, Double(abs(channel[index])) - 0.25 * fade)
            }
            #expect(largestExcess < 0.000_001, "Never louder than the ending's own fade")
        }
    }
}

struct PairControlsTests {
    private func settings(_ pairs: TonePair...) -> Settings {
        var settings = Settings()
        settings.sound = Sound(left: 200, right: 206, noiseLevel: 0, noiseType: .pink, extraPairs: pairs)
        return settings
    }

    /// Reads as fast as it can while another thread keeps switching between two
    /// favorites. Half a change would be an ear with the wrong tone, or a pair
    /// that starts at an old frequency.
    @Test(.timeLimit(.minutes(1)))
    func eachExtraPairAlwaysArrivesWholeOrOff() {
        let one = settings(TonePair(left: 700, right: 720))
        let two = settings(second, third)
        let controls = ToneControls(one)
        let writer = Thread {
            while !Thread.current.isCancelled {
                controls.apply(two)
                controls.apply(one)
            }
        }
        writer.start()
        defer { writer.cancel() }

        let command = controls.command
        var last: (TonePair?, TonePair?) = (nil, nil)
        var changes = (second: 0, third: 0)
        var halves = 0
        while changes.second < 20_000 || changes.third < 20_000 {
            let targets = controls.targets(for: command)
            if targets.secondPair != second, targets.secondPair != one.secondPair.tones { halves += 1 }
            if targets.thirdPair != third, targets.thirdPair != nil { halves += 1 }
            if targets.secondPair != last.0 { changes.second += 1 }
            if targets.thirdPair != last.1 { changes.third += 1 }
            last = (targets.secondPair, targets.thirdPair)
        }
        #expect(halves == 0)
    }

    @Test func everyFrequencyArrivesExactly() {
        let controls = ToneControls(Settings())
        #expect(controls.targets(for: controls.command).secondPair == nil)
        #expect(controls.targets(for: controls.command).thirdPair == nil)
        for pair in [TonePair(left: 40, right: 1_000), TonePair(left: 1_000, right: 40), TonePair(left: 200.1, right: 206.7)] {
            controls.apply(settings(pair, second))
            #expect(controls.targets(for: controls.command).secondPair == pair)
            #expect(controls.targets(for: controls.command).thirdPair == second)
            #expect(ToneControls(settings(pair)).targets(for: controls.command).secondPair == pair)
        }
        var off = settings(second, third)
        off.switchPair(.second, on: false)
        controls.apply(off)
        #expect(controls.targets(for: controls.command).secondPair == nil, "Its remembered values aren't sent")
        #expect(controls.targets(for: controls.command).thirdPair == third)
    }
}
