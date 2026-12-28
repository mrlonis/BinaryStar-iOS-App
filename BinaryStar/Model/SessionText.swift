//
//  SessionText.swift
//  BinaryStar
//

import Foundation

/// The words for what a timed session will do, on the main screen and in the Timer sheet.
nonisolated extension Settings {
    /// For under the timer.
    var sessionExplanation: String { sessionExplanation(minutes: "min") }

    /// For VoiceOver.
    var spokenSessionExplanation: String { sessionExplanation(minutes: "minutes") }

    /// `minutes` is the word for them. The short one keeps the text to two lines
    /// without bells, and to three with them.
    func sessionExplanation(minutes: String, locale: Locale = .current) -> String {
        var parts: [String] = []
        if startsWithBell { parts.append("Starts with a bell.") }
        if easesIn {
            parts.append(hasEaseIn
                ? "Eases in from \(Frequency.text(TonePair.easeInBeat)) Hz over \(easeInMinutes(locale)) \(minutes)."
                : noEaseIn)
        }
        parts.append(endingExplanation(minutes: minutes, speedsUp: "Speeds up"))
        return parts.joined(separator: " ")
    }

    // MARK: - Timer sheet

    /// Nil unless there's an ease-in to describe.
    var easeInFooter: String? { easeInFooter(locale: .current) }

    func easeInFooter(locale: Locale) -> String? {
        guard easesIn, timerMinutes > 0 else { return nil }
        guard hasEaseIn else { return noEaseIn }
        return "The \(isOnePair ? "beat eases" : "beats ease") in over the first \(easeInMinutes(locale)) minutes."
    }

    /// Nil without a timer.
    var endingFooter: String? {
        guard timerMinutes > 0 else { return nil }
        return endingExplanation(minutes: "minutes", speedsUp: "Speeds up the \(isOnePair ? "beat" : "beats")")
    }

    // MARK: - Parts

    private var isOnePair: Bool { extraTones.isEmpty }

    /// Whether any pair will move during an ease-in.
    private var hasEaseIn: Bool { allTones.contains { $0.atEaseIn != $0 } }

    private var noEaseIn: String { "No ease-in at \(isOnePair ? "this beat" : "these beats")." }

    /// A quarter of a whole number of minutes, so two decimals are always exact.
    private func easeInMinutes(_ locale: Locale) -> String {
        (EaseIn.duration(sessionLength: sessionLength) / 60)
            .formatted(.number.precision(.fractionLength(0...2)).locale(locale))
    }

    private func endingExplanation(minutes: String, speedsUp: String) -> String {
        switch ending {
        case .sleep:
            return "Fades to silence over the last 2 \(minutes)\(endsWithBell ? ", then a bell" : "")."
        case .wake where allTones.allSatisfy({ $0.atWake == $0 }):
            return "Fades out over the last 10 seconds\(endsWithBell ? ", then a bell" : ""). "
                + "The \(isOnePair ? "beat is" : "beats are") already 16 Hz or faster."
        case .wake:
            return "\(speedsUp) to 16 Hz over the last 3 \(minutes), "
                + (endsWithBell ? "fades out, then a bell." : "then fades out.")
        }
    }
}
