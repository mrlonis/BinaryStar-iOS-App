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

// MARK: - Text

nonisolated extension Settings {
    /// What a timed session will do, for under the timer.
    var sessionExplanation: String { sessionExplanation(minutes: "min") }

    /// For VoiceOver.
    var spokenSessionExplanation: String { sessionExplanation(minutes: "minutes") }

    /// `minutes` is the word for them. The short one keeps the text to two lines.
    func sessionExplanation(minutes: String, locale: Locale = .current) -> String {
        let pairs = allTones
        let usual = ending.explanation(for: pairs)
        guard easesIn else { return usual }
        guard pairs.contains(where: { $0.atEaseIn != $0 }) else {
            return "No ease-in at \(pairs.count == 1 ? "this beat" : "these beats"). \(usual)"
        }
        // A quarter of a whole number of minutes, so two decimals are always exact.
        let length = (EaseIn.duration(sessionLength: sessionLength) / 60)
            .formatted(.number.precision(.fractionLength(0...2)).locale(locale))
        // Any pair that eases in is also slow enough to widen.
        return "Eases in from \(Frequency.text(TonePair.easeInBeat)) Hz over \(length) \(minutes). "
            + ending.shortExplanation(minutes: minutes)
    }
}

nonisolated extension SessionEnding {
    /// Leaves room for the ease-in in front of it.
    fileprivate func shortExplanation(minutes: String) -> String {
        switch self {
        case .sleep: "Fades to silence over the last 2 \(minutes)."
        case .wake: "Widens to 16 Hz over the last 3 \(minutes), then fades out."
        }
    }
}
