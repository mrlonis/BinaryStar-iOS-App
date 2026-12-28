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
    /// Speeds up the beat, then fades out.
    case wake

    var name: String {
        switch self {
        case .sleep: "Sleep"
        case .wake: "Wake"
        }
    }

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
        return sCurve(max(0, min(1, progress)))
    }
}

nonisolated extension TonePair {
    static var wakeBeat: Double { 16 }

    /// The pair at the end of the Wake ramp. A beat that's already fast enough is
    /// left alone.
    var atWake: TonePair {
        guard abs(right - left) < Self.wakeBeat else { return self }
        return widened(to: Self.wakeBeat)
    }
}
