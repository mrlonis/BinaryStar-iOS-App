//
//  ToneControls.swift
//  BinaryStar
//

import Synchronization

/// Carries settings from the app to the audio thread, and its progress back.
///
/// The audio thread must never wait, so everything here is a lock-free atomic.
nonisolated final class ToneControls: Sendable {
    enum Action: UInt64 {
        /// Fade out.
        case stop
        /// Fade in.
        case play
        /// Go silent at once, with no fade.
        case cut
    }

    /// An action plus a running number, so that two stops can be told apart.
    struct Command: Equatable {
        fileprivate let bits: UInt64

        /// The low two bits hold the action and the rest hold the number.
        var action: Action { Action(rawValue: bits & 0b11) ?? .stop }

        fileprivate func followed(by action: Action) -> Command {
            Command(bits: ((bits >> 2) &+ 1) << 2 | action.rawValue)
        }
    }

    private let leftFrequency: Atomic<Double>
    private let rightFrequency: Atomic<Double>
    private let noiseLevel: Atomic<Double>
    private let noiseType: Atomic<NoiseType>
    private let ending: Atomic<SessionEnding>
    /// The time a restarted timer counts down from. Infinite when it's off.
    private let sessionLength: Atomic<Double>
    /// Goes up with every restart, so that both sides know which countdown a
    /// time belongs to.
    private let timerNumber = Atomic<UInt64>(0)
    private let reportedTimerNumber = Atomic<UInt64>(0)
    private let reportedTimeRemaining: Atomic<Double>
    private let reportedWakeAmount = Atomic<Double>(0)
    private let commandBits = Atomic<UInt64>(0)
    private let silencedCommandBits = Atomic<UInt64>(0)

    init(_ settings: Settings) {
        leftFrequency = Atomic(settings.leftFrequency)
        rightFrequency = Atomic(settings.rightFrequency)
        noiseLevel = Atomic(settings.noiseLevel)
        noiseType = Atomic(settings.noiseType)
        ending = Atomic(settings.ending)
        sessionLength = Atomic(settings.sessionLength)
        reportedTimeRemaining = Atomic(settings.sessionLength)
    }

    func apply(_ settings: Settings) {
        leftFrequency.store(settings.leftFrequency, ordering: .relaxed)
        rightFrequency.store(settings.rightFrequency, ordering: .relaxed)
        // The type goes first, and `targets` reads it last. So the audio thread
        // never sees a new level without its type, which would briefly be the
        // wrong sound when a favorite raises the level from 0%.
        noiseType.store(settings.noiseType, ordering: .relaxed)
        noiseLevel.store(settings.noiseLevel, ordering: .releasing)
        ending.store(settings.ending, ordering: .relaxed)
    }

    // MARK: - Timer

    /// Starts the countdown again from a new length, in seconds.
    func restartTimer(length: Double) {
        sessionLength.store(length, ordering: .relaxed)
        timerNumber.wrappingAdd(1, ordering: .releasing)
    }

    /// Seconds of playing left in the current countdown.
    var timeRemaining: Double {
        hasProgress
            ? reportedTimeRemaining.load(ordering: .relaxed)
            : sessionLength.load(ordering: .relaxed)
    }

    /// How far the tones have moved toward the Wake beat, from 0 to 1.
    var wakeAmount: Double {
        hasProgress ? reportedWakeAmount.load(ordering: .relaxed) : 0
    }

    /// Whether the audio thread has begun the current countdown.
    var hasProgress: Bool {
        reportedTimerNumber.load(ordering: .acquiring) == timerNumber.load(ordering: .acquiring)
    }

    /// Whether the timer ran out while playing and the sound has ended.
    var hasFinishedSession: Bool {
        let command = command
        return command.action == .play && isSilent(after: command)
    }

    // MARK: - Commands

    var command: Command {
        Command(bits: commandBits.load(ordering: .acquiring))
    }

    /// Safe to call from any thread.
    @discardableResult
    func send(_ action: Action) -> Command {
        var current = command
        while true {
            let next = current.followed(by: action)
            let result = commandBits.compareExchange(
                expected: current.bits,
                desired: next.bits,
                ordering: .acquiringAndReleasing
            )
            if result.exchanged { return next }
            current = Command(bits: result.original)
        }
    }

    /// Whether the audio thread has finished going silent for this exact command.
    func isSilent(after command: Command) -> Bool {
        silencedCommandBits.load(ordering: .acquiring) == command.bits
    }

    // MARK: - Audio thread

    func targets(for command: Command) -> ToneTargets {
        let noiseLevel = noiseLevel.load(ordering: .acquiring)
        return ToneTargets(
            tones: TonePair(
                left: leftFrequency.load(ordering: .relaxed),
                right: rightFrequency.load(ordering: .relaxed)
            ),
            noiseLevel: noiseLevel,
            noiseType: noiseType.load(ordering: .relaxed),
            ending: ending.load(ordering: .relaxed),
            isPlaying: command.action == .play
        )
    }

    func reportSilence(after command: Command) {
        silencedCommandBits.store(command.bits, ordering: .releasing)
    }

    /// The latest countdown's number and length.
    var timer: (number: UInt64, length: Double) {
        let number = timerNumber.load(ordering: .acquiring)
        return (number, sessionLength.load(ordering: .relaxed))
    }

    func reportProgress(timeRemaining: Double, wakeAmount: Double, timerNumber: UInt64) {
        reportedTimeRemaining.store(timeRemaining, ordering: .relaxed)
        reportedWakeAmount.store(wakeAmount, ordering: .relaxed)
        reportedTimerNumber.store(timerNumber, ordering: .releasing)
    }
}
