//
//  ModelTests.swift
//  BinaryStarTests
//

import Foundation
import Testing
@testable import BinaryStar

struct BeatTests {
    @Test(arguments: [
        (0.0, "No beat"),
        (0.1, "Delta · Deep sleep"), (3.9, "Delta · Deep sleep"),
        (4, "Theta · Deep meditation"), (7.9, "Theta · Deep meditation"),
        (8, "Alpha · Relaxed"), (12.9, "Alpha · Relaxed"),
        (13, "Beta · Alert"), (30, "Beta · Alert"),
        (30.1, "Too far apart for a clear beat"), (960, "Too far apart for a clear beat"),
    ])
    func labelsAreRightAtEveryBoundaryInBothDirections(difference: Double, label: String) {
        // Awkward starting points give differences such as 3.9999999999999858.
        for base in [40.0, 40.1, 100.1, 200.3, 333.7, 1_000 - difference] where base + difference <= 1_000 {
            for beat in [Beat(left: base, right: base + difference), Beat(left: base + difference, right: base)] {
                #expect(beat.frequency == difference)
                #expect(beat.label == label, "\(base) Hz and \(difference) Hz apart")
            }
        }
    }
}

struct NoiseTypeTests {
    /// These numbers are in people's saved settings and favorites.
    @Test func storedNumbersNeverChange() {
        #expect(NoiseType.allCases.map(\.rawValue) == [1, 0, 2, 3, 4])
    }

    @Test func namesAreInMenuOrder() {
        #expect(NoiseType.allCases.map(\.name)
            == ["White noise", "Pink noise", "Brown noise", "Ocean swells", "Ocean surf"])
        #expect(NoiseType.allCases.map(\.shortName) == ["White", "Pink", "Brown", "Ocean swells", "Ocean surf"])
    }
}

struct FrequencyTests {
    @Test func sliderCoversTheRangeInWholeHertz() {
        #expect(Frequency.value(atSliderPosition: 0) == 40)
        #expect(Frequency.value(atSliderPosition: 1) == 1_000)
        // Halfway along a logarithmic slider is 200 Hz, not 520.
        #expect(Frequency.value(atSliderPosition: 0.5) == 200)
        for hertz in 40...1_000 {
            let position = Frequency.sliderPosition(of: Double(hertz))
            #expect(Frequency.value(atSliderPosition: position) == Double(hertz))
        }
        for position in stride(from: 0, through: 1, by: 0.0137) {
            let value = Frequency.value(atSliderPosition: position)
            #expect(value == value.rounded())
        }
    }

    @Test func valuesAreClampedToOneDecimalPlace() {
        #expect(Frequency.allowed(39.9) == 40)
        #expect(Frequency.allowed(1_000.4) == 1_000)
        #expect(Frequency.allowed(-5) == 40)
        #expect(Frequency.allowed(432.54) == 432.5)
        #expect(Frequency.allowed(432.56) == 432.6)
    }

    @Test func typedNumbersFollowTheLocale() {
        let english = Locale(identifier: "en_US")
        let german = Locale(identifier: "de_DE")
        #expect(Frequency.parse("432.5", locale: english) == 432.5)
        #expect(Frequency.parse(" 432.54 ", locale: english) == 432.5)
        #expect(Frequency.parse("1,000", locale: english) == 1_000)
        #expect(Frequency.parse("432,5", locale: german) == 432.5)
        #expect(Frequency.parse("5000", locale: english) == 1_000)
        #expect(Frequency.parse("1", locale: english) == 40)
        for text in ["", " ", "abc", "NaN"] {
            #expect(Frequency.parse(text, locale: english) == nil, "\"\(text)\"")
        }
    }
}

@MainActor
struct SettingsTests {
    private let defaults: UserDefaults

    init() throws {
        let name = "SettingsTests-\(UUID().uuidString)"
        defaults = try #require(UserDefaults(suiteName: name))
    }

    @Test func firstLaunchUsesTheDefaults() {
        let settings = Settings(from: defaults)
        #expect(settings.leftFrequency == 200)
        #expect(settings.rightFrequency == 206)
        #expect(settings.noiseLevel == 0.2)
        #expect(settings.noiseType == .pink)
        #expect(settings.timerMinutes == 0)
        #expect(settings.ending == .sleep)
    }

    @Test func changesSurviveARelaunch() {
        let player = Player(defaults: defaults)
        player.settings.leftFrequency = 150.5
        player.settings.rightFrequency = 140
        player.settings.noiseLevel = 0
        player.settings.noiseType = .oceanSurf
        player.settings.timerMinutes = 45
        player.settings.ending = .wake

        #expect(Player(defaults: defaults).settings == player.settings)
        #expect(Player(defaults: defaults).beat.frequency == 10.5)
    }

    @Test(arguments: NoiseType.allCases)
    func everyNoiseTypeSurvivesARelaunch(type: NoiseType) {
        var settings = Settings()
        settings.noiseType = type
        settings.save(to: defaults)
        #expect(Settings(from: defaults) == settings)
    }

    @Test(arguments: [5, 99, 255, 256, 260, -1, Int.max, Int.min, "surf", true, Data()] as [any Sendable])
    func unknownNoiseTypesArePink(stored: any Sendable) {
        Settings().save(to: defaults)
        defaults.set(stored, forKey: "noiseType")
        // `true` counts as 1, like everywhere else in the system's storage.
        #expect(Settings(from: defaults).noiseType == (stored is Bool ? .white : .pink))
    }

    @Test func outOfRangeValuesAreCorrected() {
        var settings = Settings()
        settings.leftFrequency = 5
        settings.rightFrequency = 9_999
        settings.noiseLevel = 3
        settings.timerMinutes = 4
        #expect(settings.leftFrequency == 40)
        #expect(settings.rightFrequency == 1_000)
        #expect(settings.noiseLevel == 1)
        #expect(settings.timerMinutes == 0)
    }

    @Test(arguments: ["leftFrequency", "rightFrequency", "toneVolume", "noiseLevel"])
    func unreadableNumbersBecomeTheDefault(key: String) {
        for stored in ["loud", "nan", "", Data(), Double.nan, Double.infinity] as [Any] {
            defaults.set(stored, forKey: key)
            #expect(Settings(from: defaults) == Settings(), "\(stored)")
        }
        // Launch arguments are text.
        defaults.set("0.5", forKey: key)
        #expect(Settings(from: defaults) != Settings())
    }

    @Test func storedValuesOutOfRangeAreCorrectedToo() {
        for (key, value) in [("leftFrequency", 5.0), ("rightFrequency", 9_999), ("noiseLevel", 3), ("timerMinutes", 4)] {
            defaults.set(value, forKey: key)
        }
        let settings = Settings(from: defaults)
        #expect(settings.leftFrequency == 40)
        #expect(settings.rightFrequency == 1_000)
        #expect(settings.noiseLevel == 1)
        #expect(settings.timerMinutes == 0)
    }
}
