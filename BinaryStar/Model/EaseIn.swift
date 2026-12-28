//
//  EaseIn.swift
//  BinaryStar
//

import Foundation

/// How a timed session can begin: at 12 Hz, sliding smoothly to the chosen beat.
///
/// These are pure functions of the time. They run for every sample on the audio
/// thread, so they must stay simple arithmetic.
nonisolated enum EaseIn {
    // Computed rather than stored, for the reason given in BinauralGenerator.

    static var longestDuration: Double { 600 }

    /// How long the slide takes, in seconds. It's always over before an ending
    /// begins, even in the shortest session.
    static func duration(sessionLength: Double) -> Double {
        min(sessionLength / 4, longestDuration)
    }

    /// How far the beat still is from the person's setting, from 1 (at 12 Hz) down to 0.
    static func amount(sessionLength: Double, remaining: Double) -> Double {
        // Without a timer, both are infinite. Subtracting them wouldn't give a
        // number, and that would spoil every sample after it.
        guard sessionLength.isFinite, sessionLength > 0 else { return 0 }
        let progress = (sessionLength - remaining) / duration(sessionLength: sessionLength)
        return 1 - sCurve(max(0, min(1, progress)))
    }
}

nonisolated extension TonePair {
    static var easeInBeat: Double { 12 }

    /// The pair at the start of an ease-in.
    ///
    /// One ear moves by the same rule as in `atWake`. A beat that's already fast
    /// enough is left alone, and so is a pair with no beat, because the person
    /// chose not to have one.
    var atEaseIn: TonePair {
        // In whole tenths, so that a tiny floating-point error can't turn 12 into 11.99.
        let beat = abs(Frequency.tenths(right) - Frequency.tenths(left))
        guard beat > 0, beat < Frequency.tenths(Self.easeInBeat) else { return self }
        return widened(to: Self.easeInBeat)
    }
}
