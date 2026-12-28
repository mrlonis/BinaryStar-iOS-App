//
//  TimerLengthTests.swift
//  BinaryStarTests
//

import Foundation
import Testing
@testable import BinaryStar

private let english = Locale(identifier: "en_US")

@MainActor
struct TimerLengthTests {
    private let defaults: UserDefaults

    init() throws {
        defaults = try #require(UserDefaults(suiteName: "TimerLengthTests-\(UUID().uuidString)"))
    }

    @Test(arguments: [(0, 0), (4, 0), (5, 5), (25, 25), (480, 480), (481, 0), (-5, 0), (Int.max, 0), (Int.min, 0)])
    func onlyAllowedLengthsCount(minutes: Int, expected: Int) {
        var settings = Settings()
        settings.timerMinutes = minutes
        #expect(settings.timerMinutes == expected && settings.customTimerMinutes == expected)
        #expect(settings.sessionLength == (expected == 0 ? .infinity : Double(expected) * 60))

        // The same for one that was stored.
        defaults.set(minutes, forKey: "timerMinutes")
        #expect(Settings(from: defaults).timerMinutes == expected)
        #expect(Settings(from: defaults).customTimerMinutes == expected)
        Settings().save(to: defaults)
        defaults.set(minutes, forKey: "customTimerMinutes")
        #expect(Settings(from: defaults).timerMinutes == 0)
        #expect(Settings(from: defaults).customTimerMinutes == expected)
    }

    @Test func unreadableLengthsAreOff() {
        for stored in ["soon", Data(), [25], Double.nan] as [Any] {
            defaults.set(stored, forKey: "timerMinutes")
            defaults.set(stored, forKey: "customTimerMinutes")
            #expect(Settings(from: defaults) == Settings())
        }
    }

    @Test func theChoicesIncludeTheLastCustomLengthInOrder() {
        var settings = Settings()
        #expect(settings.timerChoices == [0, 10, 20, 30, 45, 60])
        settings.timerMinutes = 25
        #expect(settings.timerChoices == [0, 10, 20, 25, 30, 45, 60])
        settings.timerMinutes = 30
        #expect(settings.timerChoices == [0, 10, 20, 25, 30, 45, 60], "It stays")
        settings.timerMinutes = 480
        #expect(settings.timerChoices == [0, 10, 20, 30, 45, 60, 480], "A new one replaces it")
        settings.timerMinutes = 5
        #expect(settings.timerChoices == [0, 5, 10, 20, 30, 45, 60])
        for fixed in Settings.timerOptions + [481] {
            settings.timerMinutes = fixed
            #expect(settings.customTimerMinutes == 5, "\(fixed) doesn't replace it")
        }
    }

    @Test func theCustomLengthSurvivesARelaunch() {
        let player = Player(defaults: defaults)
        player.settings.timerMinutes = 25
        #expect(Player(defaults: defaults).settings == player.settings)
        #expect(Player(defaults: defaults).settings.timerMinutes == 25)
        #expect(Player(defaults: defaults).secondsRemaining == 1_500)
        player.settings.timerMinutes = 60
        #expect(Player(defaults: defaults).settings == player.settings)
        #expect(Player(defaults: defaults).settings.customTimerMinutes == 25)
    }

    /// Without playing, so this needs no audio.
    @Test func everyNewLengthRestartsTheCountdown() {
        let player = Player(defaults: defaults)
        for minutes in [480, 5, 25, 10, 25] {
            player.settings.timerMinutes = minutes
            #expect(player.secondsRemaining == minutes * 60 && !player.isTimerRunning)
        }
        // As if some of it had played.
        let timer = player.controls.timer.number
        player.settings.timerMinutes = 25
        #expect(player.controls.timer.number == timer, "The same length changes nothing")
        player.settings.timerMinutes = 26
        #expect(player.controls.timer.number == timer + 1)
    }

    @Test func typedLengthsAreWholeMinutesInRange() {
        for (text, minutes) in [("25", 25), (" 25 ", 25), ("5", 5), ("4", 5), ("0", 5), ("-3", 5), ("480", 480), ("481", 480),
                                ("99999999999999999999999", 480), ("1,000", 480), ("7.6", 8), ("30", 30)] {
            #expect(Settings.parseTimerMinutes(text, locale: english) == minutes, "\"\(text)\"")
        }
        for text in ["", " ", "abc", "NaN"] {
            #expect(Settings.parseTimerMinutes(text, locale: english) == nil, "\"\(text)\"")
        }
        #expect(Settings.parseTimerMinutes("٢٥", locale: Locale(identifier: "ar_EG")) == 25)
    }

    // MARK: - Ease-in

    /// The endings only depend on the time left, so they all begin at the same moment.
    @Test func noEaseInReachesAnEnding() {
        let begins = SessionEnding.wakeRampDuration
        for ending in [SessionEnding.sleep, .wake] {
            for remaining in stride(from: begins, through: 28_800, by: 0.25)
            where ending.gain(remaining: remaining) < 1 || ending.wakeAmount(remaining: remaining) > 0 {
                Issue.record("An ending has begun with \(remaining) seconds left")
            }
        }
        for minutes in Settings.timerRange {
            let length = Double(minutes) * 60
            #expect(EaseIn.amount(sessionLength: length, remaining: length) == 1)
            for remaining in stride(from: 0, through: begins, by: 0.25)
            where EaseIn.amount(sessionLength: length, remaining: remaining) > 0 {
                Issue.record("\(minutes) minutes still ease in with \(remaining) seconds left")
            }
        }
        // The closest there is: over with 3:45 left.
        #expect(EaseIn.duration(sessionLength: 300) == 75)
    }
}
