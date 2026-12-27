//
//  BellTests.swift
//  BinaryStarTests
//

import Foundation
import Testing
@testable import BinaryStar

private let sampleRates = [44_100.0, 48_000.0]

/// The bells as they were described, written out separately from the app's version.
private struct ExpectedBell {
    let base: Double
    let attack: Double
    /// Multiple of the base, strength, and seconds to fall by 60 dB.
    let partials: [(Double, Double, Double)]

    init(_ sound: BellSound) {
        switch sound {
        case .singingBowl:
            (base, attack) = (220, 0.03)
            partials = [(1, 1, 14), (2.77, 0.55, 9), (5.18, 0.22, 5), (8.1, 0.08, 2.5)]
        case .templeBell:
            (base, attack) = (392, 0.008)
            partials = [(0.5, 0.35, 13), (1, 1, 11), (1.19, 0.35, 7), (1.5, 0.25, 5), (2, 0.5, 5), (2.67, 0.2, 3), (4.07, 0.1, 1.6)]
        case .chime:
            (base, attack) = (784, 0.004)
            partials = [(1, 1, 8), (2.756, 0.45, 4), (5.404, 0.18, 1.6)]
        }
    }

    private func outline(at x: Double) -> Double {
        let start = x < attack ? 0.5 - 0.5 * cos(.pi * x / attack) : 1
        return 0.25 * start * max(0, min(1, (12 - x) / 2))
    }

    /// Its height this many seconds after the strike.
    func value(at x: Double) -> Double {
        guard x < 12 else { return 0 }
        let sum = partials.reduce(0) { $0 + $1.1 * pow(10, -3 * x / $1.2) * sin(2 * .pi * base * $1.0 * x) }
        return outline(at: x) * sum / partials.reduce(0) { $0 + $1.1 }
    }

    /// What it would reach if every partial were at its highest together.
    func limit(at x: Double) -> Double {
        outline(at: x) * partials.reduce(0) { $0 + $1.1 * pow(10, -3 * x / $1.2) } / partials.reduce(0) { $0 + $1.1 }
    }

    func samples(_ seconds: Double, sampleRate: Double) -> [Float] {
        (0..<Int(seconds * sampleRate)).map { Float(value(at: Double($0) / sampleRate)) }
    }
}

private func smooth(_ position: Double) -> Double {
    let position = max(0, min(1, position))
    return position * position * (3 - 2 * position)
}

private func targets(
    volume: Double = 1, noise: Double = 0, _ type: NoiseType = .pink, _ ending: SessionEnding = .sleep,
    start: Bool = false, end: Bool = false, _ sound: BellSound = .singingBowl
) -> ToneTargets {
    ToneTargets(
        toneVolume: volume, noiseLevel: noise, noiseType: type, ending: ending,
        startsWithBell: start, endsWithBell: end, bellSound: sound, isPlaying: true
    )
}

/// As loud and as busy as it gets.
private func loudest(_ type: NoiseType, start: Bool = false, end: Bool = false, _ sound: BellSound) -> ToneTargets {
    var targets = targets(noise: 1, type, .wake, start: start, end: end, sound)
    targets.secondPair = TonePair(left: 300, right: 310)
    targets.thirdPair = TonePair(left: 500, right: 503)
    return targets
}

/// A ten-minute session with this much of it left. At 2 seconds or more, it's
/// completely faded in before the end.
private func session(sampleRate: Double, remaining: Double = 600) -> Recorder {
    var recorder = Recorder(sampleRate: sampleRate, waveSeed: 7)
    recorder.generator.sessionLength = 600
    recorder.generator.timeRemaining = remaining
    return recorder
}

private func paused(_ targets: ToneTargets) -> ToneTargets {
    var targets = targets
    targets.isPlaying = false
    return targets
}

struct BellSoundTests {
    @Test(arguments: sampleRates, BellSound.allCases)
    func eachBellMatchesItsFormula(sampleRate: Double, sound: BellSound) {
        let expected = ExpectedBell(sound)
        var bell = Bell(sampleRate: sampleRate)
        #expect(!bell.isRinging)
        bell.strike(sound)
        var samples: [Double] = []
        while bell.isRinging, samples.count < Int(20 * sampleRate) { samples.append(bell.next()) }
        #expect(samples.count == Int(12 * sampleRate))
        #expect(samples[0] == 0)
        #expect(abs(samples.last!) < 1e-7, "It has faded out before it stops")
        let error = samples.indices.reduce(0) { max($0, abs(samples[$1] - expected.value(at: Double($1) / sampleRate))) }
        #expect(error < 1e-9)
        let highest = samples.reduce(0) { max($0, abs($1)) }
        #expect(highest > 0.1 && highest <= 0.25)
    }

    @Test func aReleasedBellIsSilentAfterHalfASecond() {
        var bell = Bell(sampleRate: 48_000)
        bell.strike(.singingBowl)
        for _ in 0..<48_000 { _ = bell.next() }
        bell.release()
        var count = 0
        while bell.isRinging, count < 48_000 {
            let expected = ExpectedBell(.singingBowl).value(at: 1 + Double(count) / 48_000)
            count += 1
            #expect(abs(bell.next() - expected * (1 - Double(count) / 24_000)) < 1e-9)
        }
        #expect(abs(count - 24_000) <= 1)
    }
}

struct BellSessionTests {
    /// With no time limit, or with both switches off, there's no trace of a bell.
    @Test(arguments: sampleRates)
    func withoutATimerOrASwitchNothingChanges(sampleRate: Double) {
        func render(_ targets: ToneTargets, remaining: Double) -> Recorder {
            var recorder = Recorder(sampleRate: sampleRate, waveSeed: 7)
            recorder.generator.sessionLength = remaining == .infinity ? .infinity : 600
            recorder.generator.timeRemaining = remaining
            recorder.record(targets, seconds: 3)
            recorder.record(paused(targets), seconds: 1)
            recorder.record(targets, seconds: 3)
            return recorder
        }
        for type in [NoiseType.pink, .oceanSurf] {
            let plain = render(targets(noise: 0.5, type), remaining: .infinity)
            #expect(peak(plain.left) > 0.1)
            let endless = render(targets(noise: 0.5, type, start: true, end: true, .chime), remaining: .infinity)
            #expect(endless.left == plain.left && endless.right == plain.right)
            // Without the switches, a timed session only differs from this in its last minutes.
            let timed = render(targets(noise: 0.5, type), remaining: 600)
            #expect(timed.left == plain.left && timed.right == plain.right)
        }
    }

    /// The bell alone, then everything else rising under it. Matching this from the
    /// first sample to the last also means that nothing jumps.
    @Test(arguments: sampleRates, BellSound.allCases)
    func aSessionBeginsWithTheBell(sampleRate: Double, sound: BellSound) {
        let bell = ExpectedBell(sound).samples(13, sampleRate: sampleRate)
        for type in [NoiseType.pink, .oceanSwells] {
            var plain = session(sampleRate: sampleRate)
            plain.record(targets(noise: 0.4, type), seconds: 13)
            var belled = session(sampleRate: sampleRate)
            belled.record(targets(noise: 0.4, type, start: true, sound), seconds: 13)
            #expect(belled.generator.timeRemaining == plain.generator.timeRemaining, "The countdown is the same")

            for (signal, other) in [(belled.left, plain.left), (belled.right, plain.right)] {
                let isAlone = signal[..<Int(2 * sampleRate)]
                #expect(signal[0] == 0 && peak(isAlone) > 0.1)
                #expect(isAlone.elementsEqual(bell.prefix(isAlone.count)) { abs($0 - $1) < 0.000_001 })
                var error = 0.0
                for index in Int(2 * sampleRate)..<signal.count {
                    let rise = smooth((Double(index) / sampleRate - 2) / 6)
                    error = max(error, abs(Double(signal[index]) - rise * Double(other[index]) - Double(bell[index])))
                }
                // The rise may be one sample ahead of the formula.
                #expect(error < 0.000_01)
                let after = Int(12 * sampleRate)
                #expect(signal[after...] == other[after...], "At full level, and the bell is over")
            }
            #expect(belled.left[..<Int(2 * sampleRate)] == belled.right[..<Int(2 * sampleRate)], "The same in both ears")
        }
    }

    /// Changes to the switches or the sound are for the next bell.
    @Test func settingsChangedWhileItRingsDontAffectIt() {
        var recorder = session(sampleRate: 48_000)
        recorder.record(targets(start: true, .templeBell), seconds: 0.5)
        recorder.record(targets(start: false, .chime), seconds: 1.5)
        let expected = ExpectedBell(.templeBell).samples(2, sampleRate: 48_000)
        #expect(peak(difference(recorder.left, expected)) < 0.000_001)
    }

    @Test(arguments: sampleRates)
    func aLaterStartHasNoBell(sampleRate: Double) {
        let targets = targets(noise: 0.4, start: true)
        var plain = targets
        plain.startsWithBell = false

        var recorder = session(sampleRate: sampleRate)
        recorder.record(targets, seconds: 3)
        recorder.record(paused(targets), seconds: 1)
        #expect(recorder.generator.isSilent)
        recorder.discard()
        recorder.record(targets, seconds: 3)
        // The usual fade-in: silent at first, and at full level from 1.5 seconds.
        let level = levels(recorder.left, every: 0.25, sampleRate: sampleRate)
        #expect(level[0] < 0.05 && level[1] < level[4] && level[4] > 0.2)

        // The same for a new engine that takes over.
        func takeOver(_ targets: ToneTargets, after played: Double) -> Recorder {
            var recorder = session(sampleRate: sampleRate, remaining: 600 - played)
            recorder.record(targets, seconds: 3)
            return recorder
        }
        #expect(takeOver(targets, after: 3).left == takeOver(plain, after: 3).left)
        #expect(takeOver(targets, after: 1).left == takeOver(plain, after: 1).left)
        let early = takeOver(targets, after: 0.5)
        let bell = ExpectedBell(.singingBowl).samples(2, sampleRate: sampleRate)
        #expect(peak(difference(bell, early.left)) < 0.000_001, "It rings again from the beginning")
    }

    /// Renders one buffer at a time until the end bell has died away.
    private func finish(_ recorder: inout Recorder, _ targets: ToneTargets) {
        let frames = 512.0
        while !recorder.generator.isSilent, recorder.left.count < Int(20 * recorder.sampleRate) {
            recorder.record(targets, seconds: frames / recorder.sampleRate)
        }
    }

    /// Where the bell was struck. Its first sample is 0, and the second isn't.
    private func strike(in recorder: Recorder, after end: Int) -> Int? {
        recorder.left[end...].firstIndex { $0 != 0 }.map { $0 - 1 }
    }

    @Test(arguments: [SessionEnding.sleep, .wake], BellSound.allCases)
    func aSessionEndsWithTheBell(ending: SessionEnding, sound: BellSound) throws {
        for sampleRate in sampleRates {
            let targets = targets(noise: 0.4, .pink, ending, end: true, sound)
            var plain = targets
            plain.endsWithBell = false
            var recorder = session(sampleRate: sampleRate, remaining: 2)
            recorder.record(targets, seconds: 2)
            var other = session(sampleRate: sampleRate, remaining: 2)
            other.record(plain, seconds: 2)
            #expect(recorder.left == other.left && recorder.right == other.right, "The same until 0:00")

            recorder.record(targets, seconds: 0.2)
            other.record(plain, seconds: 0.2)
            #expect(recorder.generator.timeRemaining == 0 && other.generator.timeRemaining == 0)
            #expect(!recorder.generator.isSilent && other.generator.isSilent)
            finish(&recorder, targets)
            #expect(recorder.generator.isSilent)

            let end = Int(2 * sampleRate)
            let start = try #require(strike(in: recorder, after: end + 1))
            // The largest buffer the recorder uses.
            #expect((end - 1...end + 4_096).contains(start))
            let ring = Array(recorder.left[start...])
            let expected = ExpectedBell(sound).samples(Double(ring.count) / sampleRate, sampleRate: sampleRate)
            #expect(peak(difference(Array(ring.prefix(expected.count)), expected)) < 0.000_001)
            #expect(Double(ring.count) / sampleRate >= 12 && Double(ring.count) / sampleRate < 12.1)
            #expect(recorder.left[(end + 1)...] == recorder.right[(end + 1)...], "The same in both ears")

            // It rings only once.
            recorder.discard()
            recorder.record(targets, seconds: 1)
            #expect(peak(recorder.left) == 0 && recorder.generator.isSilent)
        }
    }

    /// Playing again half a second before the end leaves no time to fade in.
    @Test func theEndBellIsAtFullLevelAfterAShortFadeIn() throws {
        var recorder = session(sampleRate: 48_000, remaining: 0.5)
        recorder.record(targets(end: true), seconds: 2)
        let start = try #require(strike(in: recorder, after: 24_001))
        let ring = Array(recorder.left[start...])
        let expected = ExpectedBell(.singingBowl).samples(1, sampleRate: 48_000)
        #expect(peak(difference(expected, ring)) < 0.000_001)
    }

    /// Compares each paused bell with one that carried on.
    @Test(arguments: sampleRates, [0.01, 1, 3])
    func pausingEitherBellFadesOutInHalfASecond(sampleRate: Double, moment: Double) {
        for isEnd in [false, true] {
            let targets = targets(noise: 0.4, start: !isEnd, end: isEnd)
            var recorder = session(sampleRate: sampleRate, remaining: isEnd ? 2 : 600)
            // Past the end of the countdown and the buffer after it.
            if isEnd { recorder.record(targets, seconds: 2.1) }
            recorder.record(targets, seconds: moment)
            recorder.discard()
            var other = recorder
            recorder.record(paused(targets), seconds: 1)
            other.record(targets, seconds: 1)
            #expect(peak(other.left) > 0.02)
            var error = 0.0
            for index in 0..<Int(0.5 * sampleRate) {
                let fade = smooth(1 - Double(index + 1) / (0.5 * sampleRate))
                error = max(error, abs(Double(recorder.left[index]) - fade * Double(other.left[index])))
            }
            #expect(error < 0.000_01)
            #expect(peak(recorder.left[(Int(0.5 * sampleRate) + 1)...]) == 0)
            #expect(recorder.generator.isSilent)
        }
    }

    /// Playing again before the fade is over brings the same bell back.
    @Test func playingAgainDuringTheFadeCarriesOn() {
        let targets = targets(end: true)
        var recorder = session(sampleRate: 48_000, remaining: 2)
        recorder.record(targets, seconds: 3)
        var other = recorder
        recorder.record(paused(targets), seconds: 0.25)
        recorder.record(targets, seconds: 3)
        #expect(!recorder.generator.isSilent)
        other.record(targets, seconds: 3.25)
        #expect(peak(recorder.left.suffix(48_000)) > 0.02)
        #expect(recorder.left.suffix(48_000) == other.left.suffix(48_000))
    }

    /// Another timer length brings the sound back, and the bell gives way to it.
    @Test(arguments: sampleRates)
    func aNewTimerFadesTheEndBellOut(sampleRate: Double) throws {
        let targets = targets(end: true)
        var recorder = session(sampleRate: sampleRate, remaining: 2)
        recorder.record(targets, seconds: 3.4)
        let start = try #require(strike(in: recorder, after: Int(2 * sampleRate) + 1))
        let restart = recorder.left.count
        recorder.generator.sessionLength = 1_200
        recorder.generator.timeRemaining = 1_200
        recorder.record(targets, seconds: 3)

        // What's left after taking the fading bell away has to be a smoothly rising tone.
        let bell = ExpectedBell(.singingBowl)
        let rest = (restart..<recorder.left.count).map { index in
            let fade = max(0, 1 - Double(index - restart + 1) / (0.5 * sampleRate))
            return recorder.left[index] - Float(fade * bell.value(at: Double(index - start) / sampleRate))
        }
        #expect(abs(rest[0]) < 0.001)
        #expect(largestBend(rest) < 1.05 * 0.25 * pow(2 * .pi * 200 / sampleRate, 2))
        #expect(abs(peak(rest.suffix(Int(sampleRate))) - 0.25) < 0.001)
        let level = levels(rest, every: 0.25, sampleRate: sampleRate)
        #expect(level[..<6] == level[..<6].sorted()[...], "It only rises")
        #expect(!recorder.generator.isSilent)
    }

    // MARK: - Loudness

    /// Adding up the most that everything can be at each moment.
    @Test(arguments: BellSound.allCases)
    func togetherTheyCannotReachTheLimit(sound: BellSound) {
        let bell = ExpectedBell(sound)
        let most = BinauralGenerator.toneLevel + BinauralGenerator.noiseCap
        let start = stride(from: 0, through: 12, by: 0.001).map { most * smooth(($0 - 2) / 6) + bell.limit(at: $0) }.max()!
        #expect(start < 0.9535)
        // Restarting at any time after the strike. The volume takes 1.5 seconds to return.
        let restart = stride(from: 0, through: 1.5, by: 0.001).map { most * $0 / 1.5 + 0.25 * max(0, 1 - $0 / 0.5) }.max()!
        #expect(restart < 0.9501)
    }

    @Test(arguments: BellSound.allCases, NoiseType.allCases)
    func nothingReachesOneAtFullVolume(sound: BellSound, type: NoiseType) {
        var highest = 0.0
        for sampleRate in sampleRates {
            var start = session(sampleRate: sampleRate)
            start.record(loudest(type, start: true, sound), seconds: 10)
            var end = session(sampleRate: sampleRate, remaining: 2)
            end.record(loudest(type, end: true, sound), seconds: 2.15)
            #expect(!end.generator.isSilent)
            end.generator.timeRemaining = 600
            end.record(loudest(type, end: true, sound), seconds: 5)
            for signal in [start.left, start.right, end.left, end.right] { highest = max(highest, peak(signal)) }
        }
        print("Highest level: \(sound), \(type): \(highest)")
        #expect(highest > 0.3 && highest < 0.9535)
    }

    @Test(arguments: [(0.1, 0.2, 0.2), (0.1, 0.0, 0.1), (1, 0.2, 1), (0.3, 1, 1)])
    func theBellIsAsLoudAsTheLouderSlider(volume: Double, noise: Double, expected: Double) {
        let bell = ExpectedBell(.singingBowl).samples(2, sampleRate: 48_000).map { $0 * Float(expected) }
        var recorder = session(sampleRate: 48_000)
        recorder.record(targets(volume: volume, noise: noise, start: true), seconds: 2)
        #expect(peak(difference(recorder.left, bell)) < 0.000_001)
    }

    @Test(arguments: sampleRates)
    func movingTheSlidersWhileItRingsIsSmooth(sampleRate: Double) throws {
        var recorder = session(sampleRate: sampleRate, remaining: 2)
        recorder.record(targets(volume: 0.1, noise: 0.2, end: true), seconds: 3)
        let start = try #require(strike(in: recorder, after: Int(2 * sampleRate) + 1))
        let quiet = recorder.left.count
        for (volume, noise) in [(0.1, 1.0), (0.1, 0.0), (1, 0), (0.5, 0.2)] {
            recorder.record(targets(volume: volume, noise: noise, end: true), seconds: 1)
        }
        // Dividing by the bell at full level leaves how loud it was at each moment.
        let bell = ExpectedBell(.singingBowl)
        var last: (index: Int, loudness: Double)?
        var largestChange = 0.0
        var loudness: [Int: Double] = [:]
        for index in quiet - 1_000..<recorder.left.count {
            let full = bell.value(at: Double(index - start) / sampleRate)
            guard abs(full) > 0.005 else { continue }
            let now = Double(recorder.left[index]) / full
            if let last { largestChange = max(largestChange, abs(now - last.loudness) / Double(index - last.index)) }
            last = (index, now)
            loudness[(index - quiet) * 10 / Int(sampleRate)] = now
        }
        // The noise level takes 0.05 seconds to change.
        #expect(largestChange < 1.05 / (0.05 * sampleRate))
        for (tenth, expected) in [(9, 1.0), (19, 0.1), (29, 1), (39, 0.5)] {
            #expect(abs(try #require(loudness[tenth]) - expected) < 0.001)
        }
    }
}

@MainActor
struct BellSettingsTests {
    private let defaults: UserDefaults

    init() throws {
        defaults = try #require(UserDefaults(suiteName: "BellSettingsTests-\(UUID().uuidString)"))
    }

    @Test func bothBellsAreOffAtFirst() {
        for settings in [Settings(), Settings(from: defaults)] {
            #expect(!settings.startsWithBell && !settings.endsWithBell && settings.bellSound == .singingBowl)
        }
        #expect(BellSound.allCases.map(\.rawValue) == [0, 1, 2], "These numbers are stored")
        #expect(BellSound.allCases.map(\.name) == ["Singing bowl", "Temple bell", "Chime"])
    }

    @Test(arguments: BellSound.allCases)
    func theBellsSurviveARelaunchAndReachTheAudio(sound: BellSound) {
        let player = Player(defaults: defaults)
        for (start, end) in [(true, false), (false, true)] {
            player.settings.startsWithBell = start
            player.settings.endsWithBell = end
            player.settings.bellSound = sound
            let next = Player(defaults: defaults)
            #expect(next.settings == player.settings && next.settings.bellSound == sound)
            for controls in [player.controls, next.controls] {
                let targets = controls.targets(for: controls.command)
                #expect(targets.startsWithBell == start && targets.endsWithBell == end && targets.bellSound == sound)
            }
        }
    }

    @Test(arguments: [3, 255, 256, 257, -1, Int.max, Int.min, "bell", Data()] as [any Sendable])
    func anUnknownBellIsTheSingingBowl(stored: any Sendable) {
        var settings = Settings()
        settings.endsWithBell = true
        settings.bellSound = .chime
        settings.save(to: defaults)
        defaults.set(stored, forKey: "bellSound")
        let loaded = Settings(from: defaults)
        #expect(loaded.bellSound == .singingBowl && loaded.endsWithBell && !loaded.startsWithBell)
    }

    @Test func favoritesNeitherStoreNorChangeTheBells() throws {
        var settings = Settings()
        let plain = settings.sound
        settings.startsWithBell = true
        settings.endsWithBell = true
        settings.bellSound = .chime
        #expect(settings.sound == plain)
        #expect(!String(decoding: try JSONEncoder().encode(settings.sound), as: UTF8.self).lowercased().contains("bell"))
        settings.sound = Sound(left: 100, right: 104, noiseLevel: 0.5, noiseType: .brown)
        #expect(settings.leftFrequency == 100)
        #expect(settings.startsWithBell && settings.endsWithBell && settings.bellSound == .chime)
    }
}
