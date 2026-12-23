//
//  ToneControls.swift
//  BinaryStar
//

import Synchronization

/// Carries settings from the app to the audio thread, and one answer back.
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
    private let commandBits = Atomic<UInt64>(0)
    private let silencedCommandBits = Atomic<UInt64>(0)

    init(leftFrequency: Double, rightFrequency: Double, noiseLevel: Double) {
        self.leftFrequency = Atomic(leftFrequency)
        self.rightFrequency = Atomic(rightFrequency)
        self.noiseLevel = Atomic(noiseLevel)
    }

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
        ToneTargets(
            leftFrequency: leftFrequency.load(ordering: .relaxed),
            rightFrequency: rightFrequency.load(ordering: .relaxed),
            noiseLevel: noiseLevel.load(ordering: .relaxed),
            isPlaying: command.action == .play
        )
    }

    func reportSilence(after command: Command) {
        silencedCommandBits.store(command.bits, ordering: .releasing)
    }
}
