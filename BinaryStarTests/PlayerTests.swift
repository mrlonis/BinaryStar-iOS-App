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
}
