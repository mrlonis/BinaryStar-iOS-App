//
//  PlayerTests.swift
//  BinaryStarTests
//

import AVFAudio
import Foundation
import MediaPlayer
import Testing
@testable import BinaryStar

/// These start the real audio engine, so they run one at a time.
@MainActor
@Suite(.serialized)
struct PlayerTests {
    /// Moves only when a test moves it.
    private final class Clock {
        var now = Date(timeIntervalSinceReferenceDate: 800_000_000)
    }

    private let player: Player
    private let health = FakeHealth(permission: .allowed)
    private let clock = Clock()

    init() throws {
        // Separate storage, so tests never touch the app's own settings.
        let name = "PlayerTests"
        let defaults = try #require(UserDefaults(suiteName: name))
        defaults.removePersistentDomain(forName: name)
        player = Player(defaults: defaults, health: health, now: { [clock] in clock.now })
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
        #expect(player.isPlaying && !player.isShowingAudioAlert)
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
        #expect(player.isPlaying && !player.isShowingAudioAlert)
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
        #expect(player.isPlaying && !player.isShowingAudioAlert)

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

    // MARK: - Ease-in

    /// Sets the timer to 10 minutes, with ease-in on.
    private func turnOnEaseIn(ending: SessionEnding = .sleep) {
        player.settings.timerMinutes = 10
        player.settings.ending = ending
        player.settings.easesIn = true
    }

    /// Everything the big number shows during this time.
    private func readings(for seconds: Double) async throws -> [Double] {
        var readings = [player.beat.frequency]
        let deadline = ContinuousClock.now + .seconds(seconds)
        while ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(5))
            if player.beat.frequency != readings.last { readings.append(player.beat.frequency) }
        }
        return readings
    }

    @Test func theReadoutFollowsAnEaseIn() async throws {
        let favorites = Favorites(defaults: try #require(UserDefaults(suiteName: "PlayerTests")))
        let favorite = favorites.add(player.settings.sound, name: "Saved")
        turnOnEaseIn()
        player.settings.secondPair = ExtraPair(pair(300, 290), isOn: true)
        player.settings.thirdPair = ExtraPair(pair(500, 530), isOn: true)
        #expect(player.beats.text == "6 + 10 + 30 Hz", "The chosen beats, before it starts")
        let settings = player.settings
        player.play()
        #expect(player.beats.text == "12 + 30 Hz beats", "It's there right away")
        #expect(try await eventually { player.secondsRemaining == 599 })
        #expect(player.beat.frequency == 12)
        #expect(player.liveTones.left == 200 && abs(player.liveTones.right - 212) < 0.01)
        #expect(player.liveExtraTones[0].left == 300 && abs(player.liveExtraTones[0].right - 288) < 0.01)
        #expect(player.liveExtraTones[1] == pair(500, 530))
        #expect(player.settings == settings, "The selectors don't change")
        let title = MPNowPlayingInfoCenter.default().nowPlayingInfo?[MPMediaItemPropertyTitle] as? String
        #expect(title == "6 + 10 + 30 Hz", "The lock screen keeps the chosen beats")
        player.settings.secondPair = player.settings.secondPair.switched(on: false)
        player.settings.thirdPair = player.settings.thirdPair.switched(on: false)
        #expect(favorites.match(for: player.settings.sound) == favorite)

        player.pause()
        #expect(try await readings(for: 1.2) == [12], "It holds while paused")
        #expect(player.isTimerRunning)
        player.resetTimer()
        #expect(player.beat.frequency == 6 && !player.isTimerRunning)
        #expect(try await readings(for: 0.5) == [6])
        player.play()
        #expect(try await readings(for: 1) == [12])
        player.pause()
    }

    private func pair(_ left: Double, _ right: Double) -> TonePair { TonePair(left: left, right: right) }

    /// Starts a session with a slide of only 10 seconds, and waits for its middle.
    private func playToTheMiddleOfASlide() async throws {
        try await expectAudio(timer: 40) { player.play() }
        try #require(await eventually { (8.5...9.5).contains(player.beat.frequency) })
    }

    @Test func anotherTimerNeverFlashesTheChosenBeat() async throws {
        turnOnEaseIn()
        try await playToTheMiddleOfASlide()
        let before = player.beat.frequency
        player.settings.timerMinutes = 20
        // The next few milliseconds of the glide may have been played by now.
        #expect(abs(player.beat.frequency - before) < 0.5, "The tones being heard have hardly moved yet")
        let up = try await readings(for: 2)
        #expect(up == up.sorted() && up.last == 12, "It only rises: \(up)")

        player.settings.timerMinutes = 0
        #expect(player.beat.frequency > 11.5)
        let down = try await readings(for: 2)
        #expect(down == down.sorted(by: >) && down.last == 6, "It only falls: \(down)")
        #expect(down.count > 3, "It glides")
        player.pause()
    }

    /// The same at the other end of a session, with and without an ease-in to glide to.
    @Test(arguments: [false, true])
    func restartingDuringAWakeRampNeverFlashesTheChosenBeat(easesIn: Bool) async throws {
        player.settings.timerMinutes = 10
        player.settings.ending = .wake
        // The second half of the ramp.
        try await expectAudio(timer: 60) { player.play() }
        try #require(await eventually { player.beat.frequency > 13 })
        let before = player.beat.frequency
        var settings = player.settings
        settings.easesIn = easesIn
        settings.timerMinutes = 20
        player.settings = settings
        let readings = try await readings(for: 2)
        #expect(abs(readings[0] - before) < 0.7)
        // A flash would be a drop of 7 Hz or more. The glide takes 1.5 seconds,
        // and the screen follows it five times a second.
        #expect(zip(readings, readings.dropFirst()).allSatisfy { $0 - $1 < 3 }, "\(readings)")
        // The way down from 16 Hz is steeper than the way up to 12, so it dips a little on the way.
        #expect(readings.min()! > (easesIn ? 10 : 5.9) && readings.last == (easesIn ? 12 : 6), "\(readings)")
        player.pause()
    }

    /// The last report from before a pause must not come back when playing starts again.
    @Test func playingAgainNeverFlashesAnOldPoint() async throws {
        turnOnEaseIn()
        try await playToTheMiddleOfASlide()
        player.pause()
        try await Task.sleep(for: .seconds(1))
        let paused = player.beat.frequency
        #expect((8...9.5).contains(paused))
        player.settings.easesIn = false
        #expect(player.beat.frequency == 6)
        player.play()
        #expect(try await readings(for: 1) == [6])

        player.pause()
        try await Task.sleep(for: .seconds(1))
        player.settings.easesIn = true
        let resumed = player.beat.frequency
        #expect(resumed < paused && resumed > 7, "One second further on")
        player.play()
        let further = try await readings(for: 1)
        #expect(further.first == resumed && further == further.sorted(by: >) && further.last! > 6.2, "\(further)")

        player.pause()
        try await Task.sleep(for: .seconds(1))
        player.resetTimer()
        #expect(player.beat.frequency == 6)
        player.play()
        #expect(try await readings(for: 1) == [12])
        player.pause()
    }

    @Test func theEaseInSwitchRestartsNothing() async throws {
        turnOnEaseIn()
        try await expectAudio(timer: 600) { player.play() }
        #expect(try await eventually { player.secondsRemaining == 599 })
        let timerNumber = player.controls.timer.number
        let command = player.controls.command
        for (easesIn, beat) in [(false, 6.0), (true, 12)] {
            let before = player.controls.timeRemaining
            player.settings.easesIn = easesIn
            #expect(player.controls.targets(for: command).easesIn == easesIn)
            #expect(try await eventually(within: 3) { player.beat.frequency == beat })
            #expect(player.controls.timeRemaining < before - 0.5, "The timer carried on")
            #expect(player.controls.timer.number == timerNumber && player.controls.command == command)
        }
        #expect(player.isPlaying && !player.isShowingAudioAlert)
        player.pause()
        try await Task.sleep(for: .seconds(1))
        let paused = player.controls.timeRemaining
        player.settings.easesIn = false
        #expect(player.beat.frequency == 6 && !player.isPlaying && player.isTimerRunning)
        #expect(player.controls.timeRemaining == paused && player.controls.timer.number == timerNumber)
    }

    @Test func aSessionEndsAtTheChosenBeatAndTheNextOneEasesIn() async throws {
        turnOnEaseIn()
        try await expectAudio(timer: 2) { player.play() }
        #expect(try await eventually(within: 5) { !player.isPlaying })
        #expect(player.secondsRemaining == 600 && player.beat.frequency == 6)
        #expect(try await readings(for: 0.5) == [6])
        player.play()
        #expect(try await readings(for: 1) == [12])
        player.pause()
    }

    @Test func withoutATimerTheSwitchDoesNothing() async throws {
        player.settings.easesIn = true
        try await expectAudio { player.play() }
        #expect(try await readings(for: 1) == [6])
        #expect(player.controls.beatAmounts.map { $0.easeIn == 0 } == true)
        player.pause()
    }

    // MARK: - Bells

    /// Plays the last 2 seconds of a 10-minute session, and on into the end bell.
    private func playToTheEndBell() async throws {
        player.settings.timerMinutes = 10
        player.settings.endsWithBell = true
        try await expectAudio(timer: 2) { player.play() }
        try #require(await eventually(within: 5) { player.secondsRemaining == 0 })
        // Only for the next session. A start bell lasts longer than these 2 seconds.
        player.settings.startsWithBell = true
        try await Task.sleep(for: .seconds(1))
        #expect(player.isPlaying && player.isTimerRunning && player.secondsRemaining == 0)
    }

    /// The session is over, and playing again starts a full one.
    private func expectAFullNewSession() async throws {
        #expect(!player.isPlaying && player.secondsRemaining == 600 && !player.isTimerRunning)
        #expect(player.controls.timer.length == 600)
        player.play()
        try #require(await eventually { player.controls.hasProgress })
        #expect(player.controls.timeRemaining > 595)
        #expect(try await eventually(within: 3) { player.secondsRemaining == 599 }, "The countdown includes the start bell")
        #expect(player.isPlaying && !player.isShowingAudioAlert)
        player.pause()
    }

    @Test func theSessionGoesOnUntilTheEndBellIsOver() async throws {
        try await playToTheEndBell()
        try await Task.sleep(for: .seconds(9))
        #expect(player.isPlaying && player.secondsRemaining == 0)
        #expect(try await eventually(within: 4) { !player.isPlaying })
        try await expectAFullNewSession()
    }

    @Test func pausingTheEndBellFinishesTheSession() async throws {
        try await playToTheEndBell()
        player.pause()
        let timerNumber = player.controls.timer.number
        #expect(!player.isPlaying)
        // Neither of these may bring the tones back during the fade.
        player.resetTimer()
        player.settings.timerMinutes = 20
        player.settings.timerMinutes = 10
        #expect(player.controls.timer.number == timerNumber && player.controls.timeRemaining == 0)
        #expect(try await eventually(within: 3) { player.secondsRemaining == 600 })
        try await expectAFullNewSession()
    }

    @Test func playingAgainWhileThePausedEndBellFadesCarriesOn() async throws {
        try await playToTheEndBell()
        player.pause()
        player.play()
        try await Task.sleep(for: .seconds(2))
        #expect(player.isPlaying && player.secondsRemaining == 0)
        // Once it's silent, playing starts a new session, even before the old one is tidied up.
        player.pause()
        let stop = player.controls.command
        try #require(await eventually(within: 3) { player.controls.isSilent(after: stop) })
        player.play()
        try #require(await eventually { player.controls.hasProgress })
        try await Task.sleep(for: .seconds(1))
        #expect(player.isPlaying && player.controls.timeRemaining > 595)
        player.pause()
    }

    @Test(arguments: [AudioSessionEvent.interruptionBegan, .outputChanged(mustPause: true)])
    func losingTheAudioDuringTheEndBellFinishesTheSession(event: AudioSessionEvent) async throws {
        try await playToTheEndBell()
        player.handle(event)
        #expect(!player.isPlaying && player.secondsRemaining == 600)
        player.handle(.interruptionEnded(shouldResume: true))
        try await Task.sleep(for: .milliseconds(500))
        try await expectAFullNewSession()
    }

    /// Unplugged headphones cut the sound even when it's already fading out.
    @Test func losingHeadphonesWhileThePausedEndBellFades() async throws {
        try await playToTheEndBell()
        player.pause()
        player.controls.send(.cut)
        player.handle(.outputChanged(mustPause: true))
        #expect(try await eventually(within: 3) { player.secondsRemaining == 600 })
        try await expectAFullNewSession()
    }

    @Test func aNewEngineDuringTheEndBellFinishesTheSession() async throws {
        try await playToTheEndBell()
        player.handle(.mediaServicesReset)
        #expect(try await eventually(within: 3) { !player.isPlaying })
        try await expectAFullNewSession()
    }

    /// The system asks for the picture on a thread of its own.
    @Test func theLockScreenShowsTheGalaxy() async throws {
        try await expectAudio { player.play() }
        let info = try #require(MPNowPlayingInfoCenter.default().nowPlayingInfo)
        let artwork = try #require(info[MPMediaItemPropertyArtwork] as? MPMediaItemArtwork)
        #expect(artwork.bounds.size == CGSize(width: 600, height: 600))
        nonisolated(unsafe) let picture = artwork
        let size = await Task.detached { picture.image(at: CGSize(width: 300, height: 300))?.size }.value
        #expect(size != nil)

        player.settings.leftFrequency = 201
        player.pause()
        let later = MPNowPlayingInfoCenter.default().nowPlayingInfo?[MPMediaItemPropertyArtwork] as? MPMediaItemArtwork
        #expect(later === artwork, "It's loaded only once")
    }

    // MARK: - Siri and Shortcuts

    /// Waits until the audio thread is really playing, with this much time left or a little less.
    private func expectPlaying(from seconds: Double, sourceLocation: SourceLocation = #_sourceLocation) async throws {
        #expect(player.isPlaying && !player.isShowingAudioAlert, sourceLocation: sourceLocation)
        try #require(await eventually { player.controls.beatAmounts != nil }, sourceLocation: sourceLocation)
        let first = player.controls.timeRemaining
        #expect(first <= seconds && first > seconds - 3, "\(first)", sourceLocation: sourceLocation)
        #expect(try await eventually { player.controls.timeRemaining < first }, sourceLocation: sourceLocation)
        #expect(player.isPlaying, sourceLocation: sourceLocation)
    }

    /// Plays from partway through a 10-minute session.
    private func playPartway(remaining: Double = 300) async throws {
        player.settings.timerMinutes = 10
        try await expectAudio(timer: remaining) { player.play() }
        try await Task.sleep(for: .milliseconds(500))
    }

    private func waitForSilence() async throws {
        let command = player.controls.command
        try #require(await eventually(within: 3) { player.controls.isSilent(after: command) })
    }

    @Test func aPlainStartIsTheSameAsPlay() async throws {
        player.settings.timerMinutes = 10
        let settings = player.settings
        try await player.startSession()
        try await expectPlaying(from: 600)

        // Already playing, so there's nothing to do.
        let command = player.controls.command, timerNumber = player.controls.timer.number
        try await player.startSession()
        #expect(player.controls.command == command && player.controls.timer.number == timerNumber)
        #expect(player.isPlaying && player.settings == settings)
        player.pause()
    }

    @Test func aPlainStartCarriesOnWithAPausedCountdown() async throws {
        try await playPartway()
        player.pause()
        try await waitForSilence()
        let paused = player.controls.timeRemaining
        try await player.startSession()
        try await expectPlaying(from: paused)
        player.pause()
    }

    @Test func startingWithAFavoriteOrALengthChangesTheSettings() async throws {
        player.settings.timerMinutes = 10
        player.settings.endsWithBell = true
        var expected = player.settings

        try await player.startSession(sound: other)
        expected.sound = other
        #expect(player.settings == expected)
        try await expectPlaying(from: 600)

        try await player.startSession(minutes: 25)
        expected.timerMinutes = 25
        #expect(player.settings == expected)
        try await expectPlaying(from: 1_500)

        let surf = Sound(left: 200, right: 206, noiseLevel: 0.2, noiseType: .oceanSurf)
        try await player.startSession(sound: surf, minutes: 20)
        expected.sound = surf
        expected.timerMinutes = 20
        #expect(player.settings == expected)
        try await expectPlaying(from: 1_200)
        let defaults = try #require(UserDefaults(suiteName: "PlayerTests"))
        #expect(Settings(from: defaults) == expected, "It survives a relaunch")
        player.pause()
    }

    @Test func aFavoriteWithoutATimerPlaysUntilPaused() async throws {
        try await player.startSession(sound: other)
        #expect(player.isPlaying && player.secondsRemaining == nil)
        #expect(try await eventually { player.controls.beatAmounts != nil })
        player.pause()
    }

    enum Moment: CaseIterable {
        case playing, fadingOut, paused, ringing, fadingOutTheBell
    }

    /// Even with the length that's already set.
    @Test(arguments: Moment.allCases, [true, false])
    func namingSomethingBeginsAFreshSession(during moment: Moment, isLength: Bool) async throws {
        switch moment {
        case .playing, .fadingOut, .paused: try await playPartway()
        case .ringing, .fadingOutTheBell: try await playToTheEndBell()
        }
        if ![.playing, .ringing].contains(moment) { player.pause() }
        if moment == .paused { try await waitForSilence() }

        if isLength {
            try await player.startSession(minutes: 10)
        } else {
            try await player.startSession(sound: other)
        }
        try await expectPlaying(from: 600)
        // Whatever the pause was still waiting for doesn't end the new session.
        try await Task.sleep(for: .seconds(1))
        #expect(player.isPlaying && player.controls.timeRemaining > 595)
        player.pause()
    }

    /// The old countdown's sound was at 12 Hz, and so is the new one's.
    @Test func aFreshSessionNeverFlashesTheChosenBeat() async throws {
        turnOnEaseIn()
        try await player.startSession()
        try #require(await eventually { player.secondsRemaining == 599 })
        player.pause()
        try await player.startSession(minutes: 10)
        #expect(try await readings(for: 1) == [12])
        try await player.startSession(minutes: 20)
        #expect(try await readings(for: 1) == [12])
        player.pause()
    }

    @Test func pausingWhileItStartsIsNotAnError() async throws {
        let start = Task { try await player.startSession(minutes: 10) }
        try #require(await eventually { player.isPlaying })
        player.pause()
        try await start.value
        #expect(!player.isPlaying && !player.isShowingAudioAlert)
    }

    /// Makes iOS refuse to turn the audio on, as it does during a phone call.
    @Test func startingThrowsWithoutAnAlertWhenAudioCannotStart() async throws {
        let method = try #require(class_getInstanceMethod(AVAudioSession.self, NSSelectorFromString("setActive:withOptions:error:")))
        let refuse: @convention(block) (AnyObject, Bool, UInt, UnsafeMutableRawPointer?) -> Bool = { _, _, _, _ in false }
        let original = method_setImplementation(method, imp_implementationWithBlock(refuse))
        defer { method_setImplementation(method, original) }

        await #expect(throws: AudioStartError.self) { try await player.startSession(minutes: 20) }
        #expect(!player.isPlaying && !player.isShowingAudioAlert)
        #expect(player.settings.timerMinutes == 20 && player.secondsRemaining == 1_200)

        // The Play button still shows it.
        player.play()
        #expect(try await eventually { player.isShowingAudioAlert })
        #expect(!player.isPlaying)
    }

    /// The session is over, and the sound is off.
    private func expectEnded(minutes: Int = 10) {
        #expect(!player.isPlaying && !player.isTimerRunning && player.secondsRemaining == minutes * 60)
        #expect(player.controls.isSilent(after: player.controls.command) || player.controls.command.action == .cut)
        #expect(MPNowPlayingInfoCenter.default().nowPlayingInfo == nil)
    }

    @Test(arguments: Moment.allCases)
    func stoppingEndsTheSession(during moment: Moment) async throws {
        switch moment {
        case .playing, .fadingOut, .paused: try await playPartway()
        case .ringing, .fadingOutTheBell: try await playToTheEndBell()
        }
        if ![.playing, .ringing].contains(moment) { player.pause() }
        if moment == .paused { try await waitForSilence() }
        await player.stopSession()
        expectEnded()
        try await expectAFullNewSession()
    }

    @Test func stoppingWhenNothingHasPlayedDoesNothing() async throws {
        player.settings.timerMinutes = 10
        let settings = player.settings
        await player.stopSession()
        expectEnded()
        #expect(player.settings == settings)
        try await expectAFullNewSession()
    }

    /// Near a Sleep ending, a fresh countdown would turn the sound back up.
    @Test func theTimerWaitsForTheFadeWhenStopping() async throws {
        try await playPartway(remaining: 60)
        let timerNumber = player.controls.timer.number
        let stop = Task { await player.stopSession() }
        try #require(await eventually { !player.isPlaying })
        let command = player.controls.command
        #expect(command.action == .stop, "It fades")
        while !player.controls.isSilent(after: command), player.controls.command == command {
            #expect(player.controls.timer.number == timerNumber)
            try await Task.sleep(for: .milliseconds(5))
        }
        await stop.value
        expectEnded()
    }

    @Test func playingAgainWhileStoppingKeepsTheSession() async throws {
        try await playPartway()
        let stop = Task { await player.stopSession() }
        try #require(await eventually { !player.isPlaying })
        player.play()
        await stop.value
        try await Task.sleep(for: .seconds(1))
        #expect(player.isPlaying && player.controls.timeRemaining < 300)
        player.pause()
    }

    /// Siri interrupts the app while it listens.
    @Test func stoppingAfterAnInterruptionIsForGood() async throws {
        try await playPartway()
        player.handle(.interruptionBegan)
        await player.stopSession()
        player.handle(.interruptionEnded(shouldResume: true))
        try await Task.sleep(for: .milliseconds(500))
        expectEnded()
    }

    @Test func startingAfterAnInterruptionPlaysAndSavesEachStretchOnce() async throws {
        player.settings.savesToHealth = true
        try await playPartway()
        let first = listen(for: 90)
        player.handle(.interruptionBegan)
        clock.now += 5
        try await player.startSession(minutes: 10)
        player.handle(.interruptionEnded(shouldResume: true))
        try await expectPlaying(from: 600)
        // Naming something while it plays doesn't split the listening.
        let start = clock.now
        listen(for: 60)
        try await player.startSession(sound: other)
        listen(for: 60)
        await player.stopSession()
        clock.now += 300
        await player.stopSession()
        try await expectSaved([first, DateInterval(start: start, end: start + 120)])
    }

    // MARK: - Apple Health

    /// Lets the clock run while the sound plays, and returns that stretch.
    @discardableResult
    private func listen(for seconds: TimeInterval) -> DateInterval {
        let start = clock.now
        clock.now += seconds
        return DateInterval(start: start, end: clock.now)
    }

    /// Waits long enough for one entry too many to show up.
    private func expectSaved(_ expected: [DateInterval]) async throws {
        _ = try await eventually(within: 3) { health.saved.count >= expected.count }
        try await Task.sleep(for: .seconds(1))
        #expect(health.saved == expected)
        #expect(health.requestCount == 0, "Playing never asks for permission")
    }

    @Test func aStretchOfListeningIsSavedOnce() async throws {
        try await expectAudio { player.play() }
        let stretch = listen(for: 90)
        // The switch counts when the sound stops, even for what came before.
        player.settings.savesToHealth = true
        player.pause()
        clock.now += 300
        player.pause()
        try await expectSaved([stretch])
    }

    /// A negative length is a clock that was set back.
    @Test(arguments: [(59.0, true), (90, false), (-3_600, true)])
    func someStretchesAreNotSaved(seconds: Double, isOn: Bool) async throws {
        player.settings.savesToHealth = true
        try await expectAudio { player.play() }
        clock.now += seconds
        player.settings.savesToHealth = isOn
        player.pause()
        try await expectSaved([])
    }

    @Test func anInterruptionSplitsTheListeningInTwo() async throws {
        player.settings.savesToHealth = true
        try await expectAudio { player.play() }
        let first = listen(for: 90)
        player.handle(.interruptionBegan)
        clock.now += 600
        try await expectAudio { player.handle(.interruptionEnded(shouldResume: true)) }
        let second = listen(for: 120)
        player.pause()
        try await expectSaved([first, second])
    }

    @Test func aNewEngineDoesNotSplitTheListening() async throws {
        player.settings.savesToHealth = true
        try await expectAudio { player.play() }
        let start = clock.now
        listen(for: 45)
        try await expectAudio { player.handle(.engineConfigurationChanged) }
        listen(for: 45)
        player.pause()
        try await expectSaved([DateInterval(start: start, end: clock.now)])
    }

    @Test func aTimerThatRunsOutSavesOnce() async throws {
        player.settings.savesToHealth = true
        player.settings.timerMinutes = 10
        try await expectAudio(timer: 2) { player.play() }
        let stretch = listen(for: 600)
        try #require(await eventually(within: 5) { !player.isPlaying })
        clock.now += 300
        try await expectSaved([stretch])
    }

    @Test func pausingTheEndBellSavesOnce() async throws {
        player.settings.savesToHealth = true
        try await playToTheEndBell()
        let stretch = listen(for: 605)
        player.pause()
        clock.now += 300
        #expect(try await eventually(within: 3) { player.secondsRemaining == 600 }, "The session is over")
        try await expectSaved([stretch])
    }
}
