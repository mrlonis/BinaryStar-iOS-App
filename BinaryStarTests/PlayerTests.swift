//
//  PlayerTests.swift
//  BinaryStarTests
//

import Foundation
import Testing
@testable import BinaryStar

/// These start the real audio engine, so they run one at a time.
@MainActor
@Suite(.serialized)
struct PlayerTests {
    private let player: Player

    init() throws {
        // Separate storage, so tests never touch the app's own settings.
        let name = "PlayerTests"
        let defaults = try #require(UserDefaults(suiteName: name))
        defaults.removePersistentDomain(forName: name)
        player = Player(defaults: defaults)
    }

    private func eventually(within seconds: Double = 10, _ condition: () -> Bool) async throws -> Bool {
        let deadline = ContinuousClock.now + .seconds(seconds)
        while ContinuousClock.now < deadline {
            if condition() { return true }
            try await Task.sleep(for: .milliseconds(20))
        }
        return condition()
    }

    /// Runs some code, then waits until the audio thread is really rendering.
    private func expectAudio(timer length: Double = .infinity, after change: () -> Void) async throws {
        // A fresh countdown has no progress until the next buffer is rendered.
        player.controls.restartTimer(length: length)
        change()
        try #require(await eventually { player.controls.hasProgress })
        #expect(player.isPlaying && player.errorMessage == nil)
    }

    @Test func interruptionPausesThenResumesWhenAdvised() async throws {
        try await expectAudio { player.play() }
        player.handle(.interruptionBegan)
        #expect(!player.isPlaying)
        try await expectAudio { player.handle(.interruptionEnded(shouldResume: true)) }
        player.pause()
    }

    @Test func interruptionStaysPausedWhenNotAdvisedToResume() async throws {
        try await expectAudio { player.play() }
        player.handle(.interruptionBegan)
        player.handle(.interruptionEnded(shouldResume: false))
        #expect(!player.isPlaying)
        // A later signal must not revive the finished interruption.
        player.handle(.interruptionEnded(shouldResume: true))
        #expect(!player.isPlaying)
    }

    @Test func pausingDuringAnInterruptionCancelsTheResume() async throws {
        try await expectAudio { player.play() }
        player.handle(.interruptionBegan)
        player.pause()
        player.handle(.interruptionEnded(shouldResume: true))
        #expect(!player.isPlaying)
    }

    @Test func losingHeadphonesPausesForGood() async throws {
        try await expectAudio { player.play() }
        player.handle(.outputChanged(mustPause: true))
        #expect(!player.isPlaying)
        // The engine also reports a change when the output does.
        player.handle(.engineConfigurationChanged)
        player.handle(.interruptionEnded(shouldResume: true))
        #expect(!player.isPlaying)
    }

    @Test func playbackEndsByItselfAndTheNextSessionStartsFresh() async throws {
        player.settings.timerMinutes = 10
        player.settings.ending = .wake
        let settings = player.settings
        #expect(player.secondsRemaining == 600 && !player.isTimerRunning)

        // Stands in for the last seconds of a ten-minute session.
        try await expectAudio(timer: 3) { player.play() }
        #expect(try await eventually(within: 1) { player.beat.frequency == 16 }, "The readout follows the live beat")
        #expect(player.isPlaying && player.isTimerRunning)
        #expect(player.settings == settings, "The selectors don't change")

        #expect(try await eventually(within: 5) { !player.isPlaying })
        #expect(player.secondsRemaining == 600 && !player.isTimerRunning)
        #expect(player.beat.frequency == 6)
        #expect(player.settings == settings)

        try await expectAudio(timer: 600) { player.play() }
        #expect(player.beat.frequency == 6)
        player.pause()
    }

    @Test func pausingPausesTheTimer() async throws {
        player.settings.timerMinutes = 10
        try await expectAudio(timer: 600) { player.play() }
        // The display rounds up, so it reads 599 after one full second.
        #expect(try await eventually { player.secondsRemaining == 599 })
        player.pause()
        try await Task.sleep(for: .seconds(1))
        let paused = player.controls.timeRemaining
        #expect(player.isTimerRunning)
        try await Task.sleep(for: .seconds(1))
        #expect(player.controls.timeRemaining == paused)

        player.resetTimer()
        #expect(player.secondsRemaining == 600 && !player.isTimerRunning)
    }

    @Test func outputAndSystemChangesKeepPlaying() async throws {
        try await expectAudio { player.play() }
        for event in [AudioSessionEvent.outputChanged(mustPause: false), .engineConfigurationChanged, .mediaServicesReset] {
            try await expectAudio { player.handle(event) }
        }
        player.pause()
    }

    // MARK: - Using a favorite

    private let other = Sound(left: 100, right: 104, noiseLevel: 0, noiseType: .pink)

    /// Uses a favorite, and checks that the countdown isn't restarted.
    private func use(_ sound: Sound) {
        let timerNumber = player.controls.timer.number
        player.settings.sound = sound
        #expect(player.controls.timer.number == timerNumber)
        let targets = player.controls.targets(for: player.controls.command)
        #expect(targets.tones == TonePair(left: sound.left, right: sound.right))
        #expect(targets.noiseLevel == sound.noiseLevel)
        // At 0%, the chosen type stays as it was.
        #expect(targets.noiseType == (sound.noiseLevel > 0 ? sound.noiseType : player.settings.noiseType))
    }

    @Test func aFavoriteChangesOnlyTheSoundAndStaysPaused() async throws {
        player.settings.timerMinutes = 20
        player.settings.ending = .wake
        var expected = player.settings
        expected.leftFrequency = 100
        expected.rightFrequency = 104
        expected.noiseLevel = 0

        use(other)
        #expect(player.settings == expected)
        #expect(player.secondsRemaining == 1_200 && !player.isTimerRunning)
        let defaults = try #require(UserDefaults(suiteName: "PlayerTests"))
        #expect(Player(defaults: defaults).settings == expected, "It survives a relaunch")
        try await Task.sleep(for: .milliseconds(500))
        #expect(!player.isPlaying)
    }

    @Test func aFavoriteKeepsPlayingAndCountingDown() async throws {
        player.settings.timerMinutes = 10
        try await expectAudio(timer: 600) { player.play() }
        #expect(try await eventually { player.secondsRemaining == 599 })
        let before = player.controls.timeRemaining
        use(other)
        #expect(player.isPlaying)
        #expect(player.controls.timeRemaining <= before)
        #expect(try await eventually { player.controls.timeRemaining < before }, "The sound carries on")
        #expect(player.isPlaying && player.errorMessage == nil)
        #expect(player.beat.frequency == 4)

        // Paused partway through, the time left stays as it was.
        player.pause()
        try await Task.sleep(for: .seconds(1))
        let paused = player.controls.timeRemaining
        let seconds = player.secondsRemaining
        #expect(paused < 600)
        use(Sound(left: 400, right: 410, noiseLevel: 0.6, noiseType: .pink))
        try await Task.sleep(for: .milliseconds(500))
        #expect(player.controls.timeRemaining == paused)
        #expect(player.secondsRemaining == seconds)
        #expect(!player.isPlaying && player.isTimerRunning)
    }

    @Test func aFavoriteWithAnotherNoiseTypeChangesOnlyTheSound() async throws {
        player.settings.timerMinutes = 10
        let surf = Sound(left: 200, right: 206, noiseLevel: 0.2, noiseType: .oceanSurf)
        use(surf)
        #expect(player.settings.noiseType == .oceanSurf && player.settings.sound == surf)
        #expect(player.secondsRemaining == 600 && !player.isTimerRunning)
        try await Task.sleep(for: .milliseconds(500))
        #expect(!player.isPlaying, "It doesn't start playing")

        try await expectAudio(timer: 600) { player.play() }
        #expect(try await eventually { player.secondsRemaining == 599 })
        let before = player.controls.timeRemaining
        use(Sound(left: 200, right: 206, noiseLevel: 0.2, noiseType: .brown))
        #expect(player.settings.noiseType == .brown)
        #expect(player.isPlaying && player.controls.timeRemaining <= before)
        #expect(try await eventually { player.controls.timeRemaining < before }, "The sound carries on")
        #expect(player.isPlaying && player.errorMessage == nil)

        use(other)
        #expect(player.settings.noiseType == .brown, "A favorite at 0% leaves the type alone")
        player.pause()
    }

    @Test func choosingANoiseTypeChangesNothingElse() async throws {
        player.settings.timerMinutes = 10
        try await expectAudio(timer: 600) { player.play() }
        #expect(try await eventually { player.secondsRemaining == 599 })
        let timerNumber = player.controls.timer.number
        let command = player.controls.command
        for type in NoiseType.allCases {
            var expected = player.settings
            expected.noiseType = type
            player.settings.noiseType = type
            #expect(player.settings == expected)
            #expect(player.controls.targets(for: command).noiseType == type)
        }
        #expect(player.controls.timer.number == timerNumber && player.controls.command == command)
        #expect(player.isPlaying)
        player.pause()
    }

    /// Favorites with two, one, and no extra pairs, first paused and then playing.
    @Test func aFavoriteWithExtraPairsChangesOnlyTheSound() async throws {
        let second = TonePair(left: 300, right: 310)
        let third = TonePair(left: 500, right: 503)
        func sound(_ extraPairs: TonePair...) -> Sound {
            Sound(left: 200, right: 206, noiseLevel: 0.2, noiseType: .pink, extraPairs: extraPairs)
        }
        func useEach() {
            for (sound, extra, text) in [(sound(second, third), [second, third], "6 + 10 + 3 Hz"),
                                         (sound(third), [third, nil], "6 + 3 Hz beats"), (sound(), [nil, nil], "6 Hz beat")] {
                let command = player.controls.command
                use(sound)
                let targets = player.controls.targets(for: command)
                #expect([targets.secondPair, targets.thirdPair] == extra)
                #expect(player.beats.text == text)
                #expect(player.controls.command == command, "Nothing starts, stops, or restarts")
            }
            #expect(player.settings.secondPair.tones == third && player.settings.thirdPair.tones == third)
        }
        player.settings.timerMinutes = 10
        useEach()
        try await Task.sleep(for: .milliseconds(500))
        #expect(!player.isPlaying && player.secondsRemaining == 600 && !player.isTimerRunning)

        try await expectAudio(timer: 600) { player.play() }
        #expect(try await eventually { player.secondsRemaining == 599 })
        let before = player.controls.timeRemaining
        useEach()
        #expect(player.isPlaying && player.controls.timeRemaining <= before)
        #expect(try await eventually { player.controls.timeRemaining < before }, "The sound carries on")
        player.pause()
    }

    @Test func everyBeatMeetsAtSixteenHertzUnlessItIsFaster() async throws {
        player.settings.secondPair = ExtraPair(TonePair(left: 300, right: 290), isOn: true)
        player.settings.timerMinutes = 10
        player.settings.ending = .wake
        #expect(player.beats.text == "6 + 10 Hz beats")
        let settings = player.settings
        try await expectAudio(timer: 9) { player.play() }
        #expect(try await eventually(within: 2) { player.beats.text == "16 Hz beat" })
        #expect(player.liveTones == TonePair(left: 200, right: 216))
        #expect(player.liveExtraTones == [TonePair(left: 300, right: 284)])
        #expect(player.settings == settings)

        player.settings.thirdPair = ExtraPair(TonePair(left: 500, right: 530), isOn: true)
        #expect(player.beats.text == "16 + 30 Hz beats")
        player.pause()
    }

    @Test func aFavoriteStillMatchesWhileWakeMovesTheBeat() async throws {
        let defaults = try #require(UserDefaults(suiteName: "PlayerTests"))
        let favorites = Favorites(defaults: defaults)
        let first = favorites.add(player.settings.sound, name: "First")
        let second = favorites.add(other, name: "Second")
        player.settings.timerMinutes = 10
        player.settings.ending = .wake

        // Stands in for the last minute, when the beat is most of the way to 16 Hz.
        try await expectAudio(timer: 60) { player.play() }
        func hasReached(from beat: Double) -> Bool {
            let amount = SessionEnding.wake.wakeAmount(remaining: player.controls.timeRemaining)
            return abs(player.beat.frequency - (beat + (16 - beat) * amount)) < 0.2
        }
        #expect(try await eventually { hasReached(from: 6) })
        #expect(player.beat.frequency > 13)
        #expect(favorites.match(for: player.settings.sound) == first)

        use(second.sound)
        #expect(try await eventually { hasReached(from: 4) }, "It moves to the matching point for the new beat")
        #expect(player.beat.frequency > 12)
        #expect(favorites.match(for: player.settings.sound) == second)
        #expect(player.isPlaying)
        player.pause()
    }
}
