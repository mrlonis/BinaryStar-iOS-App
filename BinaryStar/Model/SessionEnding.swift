//
//  SessionEnding.swift
//  BinaryStar
//

import Synchronization

/// How a timed session finishes.
///
/// These are pure functions of the time remaining. They run for every sample on
/// the audio thread, so they must stay simple arithmetic.
nonisolated enum SessionEnding: UInt8, Sendable, AtomicRepresentable {
    /// Fades everything to silence.
    case sleep
    /// Widens the beat, then fades out.
    case wake

    // Computed rather than stored, for the reason given in BinauralGenerator.

    static var sleepFadeDuration: Double { 120 }
    static var wakeRampDuration: Double { 180 }
    static var wakeFadeDuration: Double { 10 }

    /// The volume multiplier, from 1 down to 0.
    func gain(remaining: Double) -> Double {
        let duration = switch self {
        case .sleep: Self.sleepFadeDuration
        case .wake: Self.wakeFadeDuration
        }
        let level = max(0, min(1, remaining / duration))
        // Squared, because hearing works in ratios. An even slide from 1 to 0
        // seems to hold steady for most of the time and then drop suddenly.
        return level * level
    }

    /// How far the beat has moved from the person's setting (0) to the wake beat (1).
    /// The move finishes when the final fade begins.
    func wakeAmount(remaining: Double) -> Double {
        guard self == .wake else { return 0 }
        let progress = (Self.wakeRampDuration - remaining) / (Self.wakeRampDuration - Self.wakeFadeDuration)
        let clamped = max(0, min(1, progress))
        return clamped * clamped * (3 - 2 * clamped)
    }
}

nonisolated extension SessionEnding {
    /// What this ending does to these pairs, for under the timer.
    func explanation(for pairs: [TonePair]) -> String {
        let isOnePair = pairs.count == 1
        return switch self {
        case .sleep:
            "Fades to silence over the last 2 minutes."
        case .wake where pairs.allSatisfy({ $0.atWake == $0 }):
            "Fades out over the last 10 seconds. The \(isOnePair ? "beat is" : "beats are") already 16 Hz or faster."
        case .wake:
            "Widens the \(isOnePair ? "beat" : "beats") to 16 Hz over the last 3 minutes, then fades out."
        }
    }
}

/// The two tones, and where the Wake ending takes them. `EaseIn` has where they begin.
nonisolated struct TonePair: Equatable, Codable, Sendable {
    var left: Double
    var right: Double

    static var wakeBeat: Double { 16 }

    /// The pair at the end of the Wake ramp. A beat that's already fast enough is
    /// left alone.
    var atWake: TonePair {
        guard abs(right - left) < Self.wakeBeat else { return self }
        return widened(to: Self.wakeBeat)
    }

    /// The pair with a faster beat.
    ///
    /// The left ear stays put and the right moves further in the direction it's
    /// already offset. If that would leave the allowed range, the right stays
    /// put and the left moves the opposite way.
    func widened(to beat: Double) -> TonePair {
        // With no offset yet, the right ear moves up.
        let offset = right < left ? -beat : beat
        if Frequency.range.contains(left + offset) {
            return TonePair(left: left, right: left + offset)
        }
        return TonePair(left: right - offset, right: right)
    }

    /// The pair partway to `atWake`, or partway to `atEaseIn`.
    func moved(toWakeBy wakeAmount: Double, toEaseInBy easeInAmount: Double = 0) -> TonePair {
        let wake = atWake
        let easeIn = atEaseIn
        return TonePair(
            left: left + (wake.left - left) * wakeAmount + (easeIn.left - left) * easeInAmount,
            right: right + (wake.right - right) * wakeAmount + (easeIn.right - right) * easeInAmount
        )
    }
}
