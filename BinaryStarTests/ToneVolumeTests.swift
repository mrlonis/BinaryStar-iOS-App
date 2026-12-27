//
//  ToneVolumeTests.swift
//  BinaryStarTests
//

import Foundation
import SwiftUI
import Testing
import UIKit
@testable import BinaryStar

private let sampleRates = [44_100.0, 48_000.0]

private func targets(
    _ volume: Double, pairs: Int = 1, noise: Double = 0, type: NoiseType = .pink, ending: SessionEnding = .sleep,
    playing: Bool = true
) -> ToneTargets {
    ToneTargets(
        tones: TonePair(left: 200, right: 206),
        secondPair: pairs > 1 ? TonePair(left: 300, right: 310) : nil,
        thirdPair: pairs > 2 ? TonePair(left: 500, right: 504) : nil,
        toneVolume: volume, noiseLevel: noise, noiseType: type, ending: ending, isPlaying: playing
    )
}

struct ToneVolumeTests {
    // MARK: - Level

    /// These three tones reach their peaks at the same moments, so that their sum
    /// reaches the full level too.
    @Test(arguments: sampleRates, [1, 0.5, 0.1])
    func theTonesPeakAtAQuarterOfTheVolume(sampleRate: Double, volume: Double) {
        for hasThreePairs in [false, true] {
            var settings = ToneTargets(tones: TonePair(left: 100, right: 110), toneVolume: volume, noiseLevel: 0, isPlaying: true)
            if hasThreePairs {
                settings.secondPair = TonePair(left: 500, right: 550)
                settings.thirdPair = TonePair(left: 900, right: 990)
            }
            var recorder = Recorder(sampleRate: sampleRate)
            recorder.record(settings, seconds: 2)
            recorder.discard()
            recorder.record(settings, seconds: 1)
            let count = hasThreePairs ? 3.0 : 1
            for (ear, tones) in [(recorder.left, [100.0, 500, 900]), (recorder.right, [110, 550, 990])] {
                #expect(abs(peak(ear) / (0.25 * volume) - 1) < 0.002, "\(Int(count)) pairs")
                for tone in tones.prefix(Int(count)) {
                    #expect(abs(amplitude(of: tone, in: ear, sampleRate: sampleRate) / (0.25 / count * volume) - 1) < 0.0001)
                }
            }
        }
    }

    /// The renders are the same apart from the volume, which also changes along the way.
    @Test(arguments: sampleRates, [NoiseType.pink, .oceanSwells])
    func theNoiseIsUntouched(sampleRate: Double, type: NoiseType) {
        func record(volume: Double, noise: Double) -> Recorder {
            var recorder = Recorder(sampleRate: sampleRate)
            recorder.record(targets(volume, pairs: 3, noise: noise, type: type), seconds: 2)
            recorder.record(targets(volume == 1 ? 1 : 0.8, pairs: 3, noise: noise, type: type), seconds: 1)
            return recorder
        }
        let loud = record(volume: 1, noise: 1), quiet = record(volume: 0.1, noise: 1)
        let loudTones = record(volume: 1, noise: 0), quietTones = record(volume: 0.1, noise: 0)
        for ear in [\Recorder.left, \.right] {
            let change = difference(loud[keyPath: ear], quiet[keyPath: ear])
            let toneChange = difference(loudTones[keyPath: ear], quietTones[keyPath: ear])
            #expect(peak(toneChange) > 0.1)
            #expect(peak(difference(change, toneChange)) < 0.000_000_3, "Only rounding")
            #expect(rms(difference(loud[keyPath: ear], loudTones[keyPath: ear])) > 0.02, "There is noise")
        }
    }

    // MARK: - Changes

    /// Plays these volumes, each for some seconds, and compares every sample with
    /// the same sound at full volume. The volume should always be on a straight
    /// line toward the latest choice, at a speed that crosses 0 to 1 in a second.
    private func expectTheVolumeFollows(
        _ steps: [(volume: Double, seconds: Double)], sampleRate: Double, pairs: Int, timeRemaining: Double = .infinity
    ) {
        var changing = Recorder(sampleRate: sampleRate), steady = Recorder(sampleRate: sampleRate)
        changing.generator.timeRemaining = timeRemaining
        steady.generator.timeRemaining = timeRemaining
        var volume = steps[0].volume
        var largestError = 0.0
        for step in steps {
            changing.discard()
            steady.discard()
            changing.record(targets(step.volume, pairs: pairs), seconds: step.seconds)
            steady.record(targets(1, pairs: pairs), seconds: step.seconds)
            let start = volume
            for index in changing.left.indices {
                let moved = Double(index + 1) / sampleRate
                volume = step.volume > start ? min(step.volume, start + moved) : max(step.volume, start - moved)
                for ear in [\Recorder.left, \.right] {
                    let expected = Double(steady[keyPath: ear][index]) * volume
                    largestError = max(largestError, abs(Double(changing[keyPath: ear][index]) - expected))
                }
            }
        }
        #expect(largestError < 0.000_000_1)
    }

    /// From 10% to 100% takes 0.9 seconds. A change of 1% is over in a hundredth of one.
    @Test(arguments: sampleRates, [1, 3])
    func itGlidesUpAndDown(sampleRate: Double, pairs: Int) {
        expectTheVolumeFollows([(0.1, 1.6), (1, 1), (0.1, 1), (0.11, 0.1), (1, 1)], sampleRate: sampleRate, pairs: pairs)
    }

    @Test(arguments: sampleRates, [1, 3])
    func changingItAgainPartwayTurnsAround(sampleRate: Double, pairs: Int) {
        expectTheVolumeFollows(
            [(0.1, 1.6), (1, 0.3), (0.1, 0.1), (0.9, 0.013), (0.2, 0.5), (1, 0.45), (0.5, 0.2), (0.7, 1)],
            sampleRate: sampleRate, pairs: pairs
        )
    }

    /// Two minutes of fading, joined partway.
    @Test(arguments: sampleRates)
    func itGlidesDuringASleepFade(sampleRate: Double) {
        expectTheVolumeFollows(
            [(0.1, 1.6), (1, 1), (0.1, 0.4), (1, 1)], sampleRate: sampleRate, pairs: 1, timeRemaining: 90
        )
    }

    /// Doesn't lean on the comparison above: looks for clicks in the sound itself.
    @Test(arguments: sampleRates)
    func itNeverJumps(sampleRate: Double) {
        var recorder = Recorder(sampleRate: sampleRate)
        recorder.record(targets(0.1), seconds: 1.6)
        for (volume, seconds) in [(1.0, 1.0), (0.1, 1), (1, 0.4), (0.3, 0.02), (1, 0.03), (0.1, 0.5), (1, 1)] {
            recorder.record(targets(volume), seconds: seconds)
        }
        let angle = 2 * Double.pi * 206 / sampleRate
        for ear in [recorder.left, recorder.right] {
            // The steepest a wave this fast can be, plus the slope of the glide.
            #expect(largestStep(ear) < 0.25 * (angle + 1 / sampleRate) * 1.001)
            #expect(largestBend(ear) < 0.25 * angle * angle * 1.5)
        }
    }

    /// The first sound after a pause is already at the new level, not on its way to it.
    @Test(arguments: sampleRates, [1.0, 0.1])
    func changingItWhilePausedStartsAtTheNewLevel(sampleRate: Double, volume: Double) {
        var changing = Recorder(sampleRate: sampleRate), steady = Recorder(sampleRate: sampleRate)
        let old = volume == 1 ? 0.1 : 1
        changing.record(targets(old), seconds: 1)
        changing.record(targets(old, playing: false), seconds: 0.6)
        steady.record(targets(1), seconds: 1)
        steady.record(targets(1, playing: false), seconds: 0.6)
        #expect(changing.generator.isSilent)
        changing.discard()
        steady.discard()
        changing.record(targets(volume), seconds: 2)
        steady.record(targets(1), seconds: 2)
        #expect(peak(steady.left) > 0.24)
        for ear in [\Recorder.left, \.right] {
            let expected = steady[keyPath: ear].map { $0 * Float(volume) }
            #expect(peak(difference(changing[keyPath: ear], expected)) < 0.000_000_1)
        }
    }

    @Test func settingsReachTheAudioThread() {
        var settings = Settings()
        settings.toneVolume = 0.35
        let controls = ToneControls(settings)
        #expect(controls.playingTargets.toneVolume == 0.35)
        settings.toneVolume = 0.8
        controls.apply(settings)
        #expect(controls.playingTargets.toneVolume == 0.8)
        #expect(controls.playingTargets.noiseLevel == 0.2)
    }
}

// MARK: - Settings and favorites

@MainActor
struct ToneVolumeSettingsTests {
    private let defaults: UserDefaults

    init() throws {
        defaults = try #require(UserDefaults(suiteName: "ToneVolumeTests-\(UUID().uuidString)"))
    }

    @Test func itIsFullAtFirstAndSurvivesARelaunch() {
        #expect(Settings().toneVolume == 1 && Settings(from: defaults).toneVolume == 1)
        let player = Player(defaults: defaults)
        player.settings.toneVolume = 0.35
        #expect(Settings(from: defaults).toneVolume == 0.35)
        #expect(Player(defaults: defaults).settings == player.settings)
    }

    @Test func valuesOutOfRangeAreCorrected() {
        var settings = Settings()
        for (value, allowed) in [(3, 1.0), (1.01, 1), (0.09, 0.1), (0, 0.1), (-5, 0.1), (.infinity, 1), (0.42, 0.42)] {
            settings.toneVolume = value
            #expect(settings.toneVolume == allowed)
            defaults.set(value, forKey: "toneVolume")
            #expect(Settings(from: defaults).toneVolume == (value.isFinite ? allowed : 1))
        }
        for unreadable in ["loud", Data(), [0.5], Double.nan] as [Any] {
            defaults.set(unreadable, forKey: "toneVolume")
            #expect(Settings(from: defaults).toneVolume == 1)
        }
    }

    private func sound(_ volume: Double, extraPairs: [TonePair] = [], noise: Double = 0.2) -> Sound {
        Sound(left: 200, right: 206, toneVolume: volume, noiseLevel: noise, noiseType: .pink, extraPairs: extraPairs)
    }

    @Test func favoritesStoreAndMatchEveryPercentage() {
        let favorites = Favorites(defaults: defaults)
        for percent in 10...100 {
            favorites.add(sound(Double(percent) / 100), name: "\(percent)")
        }
        let relaunched = Favorites(defaults: defaults)
        #expect(relaunched.all == favorites.all)
        var settings = Settings()
        for percent in 10...100 {
            // The slider counts up in hundredths from 0.1, which can differ in the last digit.
            for volume in [Double(percent) / 100, 0.1 + Double(percent - 10) * 0.01] {
                settings.toneVolume = volume
                #expect(relaunched.match(for: settings.sound)?.name == "\(percent)")
            }
        }
        #expect(sound(0.02) == sound(0.1) && sound(4) == sound(1), "Limited like the settings")
    }

    @Test func usingAFavoriteSetsTheVolume() {
        var settings = Settings()
        settings.sound = sound(0.1)
        #expect(settings.toneVolume == 0.1 && settings.sound == sound(0.1))
        settings.sound = sound(1)
        #expect(settings.toneVolume == 1)
    }

    @Test func aFavoriteWithoutAReadableVolumeIsSkipped() throws {
        func entry(_ name: String, volume: Any?) -> [String: Any] {
            var sound: [String: Any] = ["left": 200, "right": 206, "noiseLevel": 0.2, "noiseType": 0, "extraPairs": [Any]()]
            sound["toneVolume"] = volume
            return ["id": UUID().uuidString, "name": name, "sound": sound]
        }
        let stored = [
            entry("Good", volume: 0.6), entry("Bad", volume: nil), entry("Bad", volume: "0.6"), entry("Bad", volume: NSNull()),
            entry("Too much", volume: 7), entry("Too little", volume: 0), entry("Rounded", volume: 0.4567),
        ]
        defaults.set(try JSONSerialization.data(withJSONObject: stored), forKey: "favorites")
        let all = Favorites(defaults: defaults).all
        #expect(all.map(\.name) == ["Good", "Too much", "Too little", "Rounded"])
        #expect(all.map(\.sound.toneVolume) == [0.6, 1, 0.1, 0.46])
    }

    @Test func theWordingNamesItOnlyBelowFullVolume() {
        let pairs = [TonePair(left: 300, right: 310), TonePair(left: 500, right: 503)]
        #expect(sound(0.6).text == "Left 200 · Right 206 · Tones 60% · Pink 20%")
        #expect(sound(0.6).spokenText == "left 200 hertz, right 206 hertz, tones 60 percent, pink noise 20 percent")
        #expect(sound(1).text == "Left 200 · Right 206 · Pink 20%")
        #expect(sound(1).spokenText == "left 200 hertz, right 206 hertz, pink noise 20 percent")
        #expect(sound(0.997).text == sound(1).text, "It would say 100%")
        #expect(sound(0.1, noise: 0).text == "Left 200 · Right 206 · Tones 10% · Noise 0%")

        #expect(sound(0.6, extraPairs: pairs).text
            == "Left 200 · Right 206\nLeft 300 · Right 310\nLeft 500 · Right 503\nTones 60% · Pink 20%")
        #expect(sound(0.6, extraPairs: pairs).spokenText.hasSuffix("right 503 hertz, tones 60 percent, pink noise 20 percent"))
        #expect(sound(1, extraPairs: pairs).text.hasSuffix("Right 503\nPink 20%"))
        for volume in [0.1, 1] { #expect(Favorite.suggestedName(for: sound(volume), avoiding: []) == "6 Hz beat") }
    }
}

// MARK: - The row

@MainActor
struct ToneSliderTests {
    private func height(_ row: some View, at size: DynamicTypeSize) -> CGFloat {
        UIHostingController(rootView: row.dynamicTypeSize(size))
            .sizeThatFits(in: CGSize(width: 327, height: 10_000)).height
    }

    /// One line of text and a slider, so nothing wraps even at the largest size.
    @Test(arguments: DynamicTypeSize.allCases)
    func itIsAsTallAsAnyRowWithOneLine(size: DynamicTypeSize) {
        let oneLine = VStack(spacing: 0) {
            Text("A").font(.subheadline)
            Slider(value: .constant(0.5))
        }
        #expect(height(ToneSlider(volume: .constant(1)), at: size) == height(oneLine, at: size))
        if !size.isAccessibilitySize {
            let noise = NoiseSlider(type: .constant(.pink), level: .constant(1))
            #expect(height(ToneSlider(volume: .constant(1)), at: size) == height(noise, at: size), "The same as the row below it")
        }
    }
}
