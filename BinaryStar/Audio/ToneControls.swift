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
    private let secondPair: Atomic<ExtraTones>
    private let thirdPair: Atomic<ExtraTones>
    private let toneVolume: Atomic<Double>
    private let noise: Atomic<Noise>
    private let ending: Atomic<SessionEnding>
    private let easesIn: Atomic<Bool>
    private let startsWithBell: Atomic<Bool>
    private let endsWithBell: Atomic<Bool>
    private let bellSound: Atomic<BellSound>
    /// The time a restarted timer counts down from. Infinite when it's off.
    private let sessionLength: Atomic<Double>
    /// Goes up with every restart, so that both sides know which countdown a
    /// time belongs to.
    private let timerNumber = Atomic<UInt64>(0)
    private let reportedTimerNumber = Atomic<UInt64>(0)
    private let reportedTimeRemaining: Atomic<Double>
    private let reportedWakeAmount = Atomic<Double>(0)
    private let reportedEaseInAmount = Atomic<Double>(0)
    /// The command that the audio thread was following when it last reported.
    /// None at first, which a number this large stands for.
    private let reportedCommandBits = Atomic<UInt64>(.max)
    private let commandBits = Atomic<UInt64>(0)
    private let silencedCommandBits = Atomic<UInt64>(0)

    init(_ settings: Settings) {
        leftFrequency = Atomic(settings.leftFrequency)
        rightFrequency = Atomic(settings.rightFrequency)
        secondPair = Atomic(ExtraTones(pair: settings.secondPair.playing))
        thirdPair = Atomic(ExtraTones(pair: settings.thirdPair.playing))
        toneVolume = Atomic(settings.toneVolume)
        noise = Atomic(Noise(type: settings.noiseType, level: settings.noiseLevel))
        ending = Atomic(settings.ending)
        easesIn = Atomic(settings.easesIn)
        startsWithBell = Atomic(settings.startsWithBell)
        endsWithBell = Atomic(settings.endsWithBell)
        bellSound = Atomic(settings.bellSound)
        sessionLength = Atomic(settings.sessionLength)
        reportedTimeRemaining = Atomic(settings.sessionLength)
    }

    func apply(_ settings: Settings) {
        leftFrequency.store(settings.leftFrequency, ordering: .relaxed)
        rightFrequency.store(settings.rightFrequency, ordering: .relaxed)
        secondPair.store(ExtraTones(pair: settings.secondPair.playing), ordering: .relaxed)
        thirdPair.store(ExtraTones(pair: settings.thirdPair.playing), ordering: .relaxed)
        toneVolume.store(settings.toneVolume, ordering: .relaxed)
        noise.store(Noise(type: settings.noiseType, level: settings.noiseLevel), ordering: .relaxed)
        ending.store(settings.ending, ordering: .relaxed)
        easesIn.store(settings.easesIn, ordering: .relaxed)
        startsWithBell.store(settings.startsWithBell, ordering: .relaxed)
        endsWithBell.store(settings.endsWithBell, ordering: .relaxed)
        bellSound.store(settings.bellSound, ordering: .relaxed)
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

    /// How far the tones have moved toward the Wake beat, and toward the 12 Hz of
    /// an ease-in. Each is from 0 to 1.
    ///
    /// Nil until the audio thread has caught up with the latest command and
    /// countdown. Its report from before then may no longer be right.
    var beatAmounts: (wake: Double, easeIn: Double)? {
        guard hasProgress, reportedCommandBits.load(ordering: .acquiring) == command.bits else { return nil }
        return (reportedWakeAmount.load(ordering: .relaxed), reportedEaseInAmount.load(ordering: .relaxed))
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
        let noise = noise.load(ordering: .relaxed)
        return ToneTargets(
            tones: TonePair(
                left: leftFrequency.load(ordering: .relaxed),
                right: rightFrequency.load(ordering: .relaxed)
            ),
            secondPair: secondPair.load(ordering: .relaxed).pair,
            thirdPair: thirdPair.load(ordering: .relaxed).pair,
            toneVolume: toneVolume.load(ordering: .relaxed),
            noiseLevel: noise.level,
            noiseType: noise.type,
            ending: ending.load(ordering: .relaxed),
            easesIn: easesIn.load(ordering: .relaxed),
            startsWithBell: startsWithBell.load(ordering: .relaxed),
            endsWithBell: endsWithBell.load(ordering: .relaxed),
            bellSound: bellSound.load(ordering: .relaxed),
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

    func reportProgress(
        timeRemaining: Double, wakeAmount: Double, easeInAmount: Double, command: Command, timerNumber: UInt64
    ) {
        reportedTimeRemaining.store(timeRemaining, ordering: .relaxed)
        reportedWakeAmount.store(wakeAmount, ordering: .relaxed)
        reportedEaseInAmount.store(easeInAmount, ordering: .relaxed)
        reportedCommandBits.store(command.bits, ordering: .releasing)
        reportedTimerNumber.store(timerNumber, ordering: .releasing)
    }
}

/// The kind of noise and its level, stored as one atomic value.
///
/// With an atomic for each, the audio thread could catch a favorite halfway: its
/// sound with the old level. That looks the same as choosing a sound and then
/// moving the slider, but the level has to move at a different speed.
private nonisolated struct Noise: AtomicRepresentable {
    var type: NoiseType
    var level: Double

    static func encodeAtomicRepresentation(_ noise: consuming Noise) -> WordPair.AtomicRepresentation {
        WordPair.encodeAtomicRepresentation(
            WordPair(first: UInt(noise.type.rawValue), second: UInt(noise.level.bitPattern))
        )
    }

    static func decodeAtomicRepresentation(_ storage: consuming WordPair.AtomicRepresentation) -> Noise {
        let words = WordPair.decodeAtomicRepresentation(storage)
        return Noise(
            type: NoiseType(rawValue: UInt8(truncatingIfNeeded: words.first)) ?? .pink,
            level: Double(bitPattern: UInt64(words.second))
        )
    }
}

/// An extra pair's two frequencies, or nil while it's off, stored as one atomic value.
///
/// With separate atomics, the audio thread could see a pair switched on with an
/// old frequency. It would start there and then audibly slide to the right one.
private nonisolated struct ExtraTones: AtomicRepresentable {
    var pair: TonePair?

    /// Off is stored as two zeros, because no tone can be 0 Hz.
    static func encodeAtomicRepresentation(_ tones: consuming ExtraTones) -> WordPair.AtomicRepresentation {
        WordPair.encodeAtomicRepresentation(
            WordPair(first: UInt((tones.pair?.left ?? 0).bitPattern), second: UInt((tones.pair?.right ?? 0).bitPattern))
        )
    }

    static func decodeAtomicRepresentation(_ storage: consuming WordPair.AtomicRepresentation) -> ExtraTones {
        let words = WordPair.decodeAtomicRepresentation(storage)
        guard words.first != 0, words.second != 0 else { return ExtraTones(pair: nil) }
        return ExtraTones(
            pair: TonePair(
                left: Double(bitPattern: UInt64(words.first)),
                right: Double(bitPattern: UInt64(words.second))
            )
        )
    }
}
