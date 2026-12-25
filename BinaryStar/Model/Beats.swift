//
//  Beats.swift
//  BinaryStar
//

import Foundation

/// The beats of all the pairs that are on, and the words for them.
///
/// The main screen, the lock screen, and favorites all get their text here, so
/// they always agree.
nonisolated struct Beats: Equatable, Sendable {
    /// One for each pair, in order.
    private let all: [Beat]
    /// Without repeats, and without pairs that have no beat unless none of them do.
    private let distinct: [Beat]

    /// There must be at least one.
    init(_ beats: [Beat]) {
        all = beats
        let audible = beats.filter { $0.frequency > 0 }
        distinct = (audible.isEmpty ? beats : audible).reduce(into: []) { result, beat in
            if !result.contains(beat) { result.append(beat) }
        }
    }

    init(_ pairs: [TonePair]) {
        self.init(pairs.map(Beat.init))
    }

    // MARK: - Text

    /// Such as "6 Hz" or "6 + 10 Hz".
    var shortText: String {
        "\(distinct.map { Frequency.text($0.frequency) }.joined(separator: " + ")) Hz"
    }

    /// Such as "6 Hz beat", "6 + 10 Hz beats", or "6 + 10 + 3 Hz", which has no
    /// room for the last word.
    var text: String {
        switch distinct.count {
        case 1: "\(shortText) beat"
        case 2: "\(shortText) beats"
        default: shortText
        }
    }

    /// Such as "Theta · Deep meditation" or "Theta + Alpha".
    var label: String {
        label { $0.joined(separator: " + ") }
    }

    // MARK: - For VoiceOver

    /// Such as "6 hertz beat" or "6 hertz and 10 hertz beats".
    var spokenText: String {
        let beats = distinct.map { Frequency.spokenText($0.frequency) }.formatted(.list(type: .and))
        return "\(beats) \(distinct.count == 1 ? "beat" : "beats")"
    }

    /// Such as "Theta · Deep meditation" or "Theta and Alpha".
    var spokenLabel: String {
        label { $0.formatted(.list(type: .and)) }
    }

    private func label(joining names: ([String]) -> String) -> String {
        if !distinct.allSatisfy(\.isTooFarApart), all.contains(where: \.isTooFarApart) {
            // Counts pairs, because two of them can have the same beat.
            return all.count(where: \.isTooFarApart) == 1 ? "One pair is too far apart" : "Two pairs are too far apart"
        }
        let ranges = distinct.compactMap(\.range?.name).reduce(into: [String]()) { result, name in
            if !result.contains(name) { result.append(name) }
        }
        return ranges.count > 1 ? names(ranges) : distinct[0].label
    }
}
