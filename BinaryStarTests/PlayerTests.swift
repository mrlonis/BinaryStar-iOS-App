//
//  PlayerTests.swift
//  BinaryStarTests
//

import Testing
@testable import BinaryStar

/// These start the real audio engine, so they run one at a time.
@MainActor
@Suite(.serialized)
struct PlayerTests {
    private let player = Player()

    /// Starts playback and waits long enough for a failed start to show up.
    private func startPlaying() async throws {
        #expect(!player.isPlaying)
        player.play()
        try await Task.sleep(for: .seconds(1))
        try #require(player.isPlaying && player.errorMessage == nil)
    }

    @Test func interruptionPausesThenResumesWhenAdvised() async throws {
        try await startPlaying()
        player.handle(.interruptionBegan)
        #expect(!player.isPlaying)
        player.handle(.interruptionEnded(shouldResume: true))
        try await Task.sleep(for: .seconds(1))
        #expect(player.isPlaying && player.errorMessage == nil)
        player.pause()
    }

    @Test func interruptionStaysPausedWhenNotAdvisedToResume() async throws {
        try await startPlaying()
        player.handle(.interruptionBegan)
        player.handle(.interruptionEnded(shouldResume: false))
        #expect(!player.isPlaying)
        // A later signal must not revive the finished interruption.
        player.handle(.interruptionEnded(shouldResume: true))
        #expect(!player.isPlaying)
    }

    @Test func pausingDuringAnInterruptionCancelsTheResume() async throws {
        try await startPlaying()
        player.handle(.interruptionBegan)
        player.pause()
        player.handle(.interruptionEnded(shouldResume: true))
        #expect(!player.isPlaying)
    }

    @Test func losingHeadphonesPausesForGood() async throws {
        try await startPlaying()
        player.handle(.outputChanged(mustPause: true))
        #expect(!player.isPlaying)
        // The engine also reports a change when the output does.
        player.handle(.engineConfigurationChanged)
        player.handle(.interruptionEnded(shouldResume: true))
        #expect(!player.isPlaying)
    }

    @Test func outputAndSystemChangesKeepPlaying() async throws {
        try await startPlaying()
        for event in [AudioSessionEvent.outputChanged(mustPause: false), .engineConfigurationChanged, .mediaServicesReset] {
            player.handle(event)
            try await Task.sleep(for: .milliseconds(700))
            #expect(player.isPlaying && player.errorMessage == nil)
        }
        player.pause()
    }
}
