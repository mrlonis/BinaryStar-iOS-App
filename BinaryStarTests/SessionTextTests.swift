//
//  SessionTextTests.swift
//  BinaryStarTests
//

import Foundation
import SwiftUI
import Testing
import UIKit
@testable import BinaryStar

private func pair(_ left: Double, _ right: Double) -> TonePair { TonePair(left: left, right: right) }

private func settings(
    minutes: Int = 20, _ ending: SessionEnding = .sleep, easesIn: Bool = false,
    startBell: Bool = false, endBell: Bool = false, _ pairs: [TonePair] = [pair(200, 206)]
) -> Settings {
    var settings = Settings()
    settings.sound = Sound(
        left: pairs[0].left, right: pairs[0].right, noiseLevel: 0.2, noiseType: .pink, extraPairs: Array(pairs.dropFirst())
    )
    settings.timerMinutes = minutes
    settings.ending = ending
    settings.easesIn = easesIn
    settings.startsWithBell = startBell
    settings.endsWithBell = endBell
    return settings
}

struct SessionTextTests {
    private static let one = [pair(200, 206)]
    /// One of these moves, and that's enough.
    private static let several = [pair(200, 230), pair(300, 300), pair(500, 503)]
    private static let fast = [pair(200, 230)]
    private static let severalFast = [pair(200, 216), pair(300, 340), pair(500, 480)]
    private static let english = Locale(identifier: "en_US")

    private func text(_ settings: Settings, _ minutes: String = "min") -> String {
        settings.sessionExplanation(minutes: minutes, locale: Self.english)
    }

    /// Every ending, on the main screen, for VoiceOver, and in the Timer sheet.
    @Test(arguments: [one, several, fast, severalFast], [false, true])
    func theEndingIsDescribed(pairs: [TonePair], bell: Bool) {
        let sleep = settings(.sleep, endBell: bell, pairs), wake = settings(.wake, endBell: bell, pairs)
        for word in ["min", "minutes"] {
            let expected = "Fades to silence over the last 2 \(word)" + (bell ? ", then a bell." : ".")
            #expect(text(sleep, word) == expected)
            if word == "minutes" { #expect(sleep.endingFooter == expected) }
        }
        let isOne = pairs.count == 1
        if pairs == Self.fast || pairs == Self.severalFast {
            let expected = "Fades out over the last 10 seconds\(bell ? ", then a bell" : ""). "
                + (isOne ? "The beat is already 16 Hz or faster." : "The beats are already 16 Hz or faster.")
            #expect(text(wake) == expected && text(wake, "minutes") == expected && wake.endingFooter == expected)
        } else {
            let end = bell ? "fades out, then a bell." : "then fades out."
            #expect(text(wake) == "Speeds up to 16 Hz over the last 3 min, \(end)")
            #expect(text(wake, "minutes") == "Speeds up to 16 Hz over the last 3 minutes, \(end)")
            #expect(wake.endingFooter == "Speeds up the \(isOne ? "beat" : "beats") to 16 Hz over the last 3 minutes, \(end)")
        }
    }

    /// The start bell, the ease-in, and the ending, in that order.
    @Test(arguments: [SessionEnding.sleep, .wake], [false, true])
    func thePartsAreInOrder(ending: SessionEnding, endBell: Bool) {
        for pairs in [Self.one, Self.several, Self.fast, Self.severalFast, [pair(200, 212)], [pair(200, 200), pair(300, 313)]] {
            let isStill = pairs != Self.one && pairs != Self.several
            for word in ["min", "minutes"] {
                let end = text(settings(ending, endBell: endBell, pairs), word)
                let easeIn = isStill
                    ? (pairs.count == 1 ? "No ease-in at this beat." : "No ease-in at these beats.")
                    : "Eases in from 12 Hz over 5 \(word)."
                #expect(text(settings(ending, startBell: true, endBell: endBell, pairs), word) == "Starts with a bell. \(end)")
                #expect(text(settings(ending, easesIn: true, endBell: endBell, pairs), word) == "\(easeIn) \(end)")
                #expect(text(settings(ending, easesIn: true, startBell: true, endBell: endBell, pairs), word)
                    == "Starts with a bell. \(easeIn) \(end)")
            }
        }
    }

    @Test(arguments: [(5, "1.25"), (6, "1.5"), (10, "2.5"), (20, "5"), (25, "6.25"), (30, "7.5"), (35, "8.75"), (39, "9.75"),
                      (41, "10"), (45, "10"), (60, "10"), (480, "10")])
    func theEaseInHasItsExactLength(minutes: Int, length: String) {
        let one = settings(minutes: minutes, easesIn: true, Self.one)
        #expect(text(one) == "Eases in from 12 Hz over \(length) min. Fades to silence over the last 2 min.")
        #expect(one.easeInFooter(locale: Self.english) == "The beat eases in over the first \(length) minutes.")
        #expect(settings(minutes: minutes, easesIn: true, Self.several).easeInFooter(locale: Self.english)
            == "The beats ease in over the first \(length) minutes.")
    }

    @Test func theLengthIsInThePersonsOwnFormat() {
        let settings = settings(minutes: 10, easesIn: true), german = Locale(identifier: "de_DE")
        #expect(settings.sessionExplanation(minutes: "min", locale: german).hasPrefix("Eases in from 12 Hz over 2,5 min."))
        #expect(settings.easeInFooter(locale: german) == "The beat eases in over the first 2,5 minutes.")
    }

    @Test func theSheetsTextComesAndGoesWithItsSwitches() {
        #expect(settings(easesIn: true, Self.fast).easeInFooter == "No ease-in at this beat.")
        #expect(settings(easesIn: true, Self.severalFast).easeInFooter == "No ease-in at these beats.")
        #expect(settings(easesIn: false).easeInFooter == nil)
        let off = settings(minutes: 0, easesIn: true)
        #expect(off.easeInFooter == nil && off.endingFooter == nil)
    }
}

@MainActor
struct SessionTextLayoutTests {
    private func height(_ text: String, width: Double) -> CGFloat {
        UIHostingController(rootView: Text(text).font(.footnote).dynamicTypeSize(.large))
            .sizeThatFits(in: CGSize(width: width, height: 10_000)).height
    }

    /// The same widths as in `BeatReadoutTests`.
    @Test(arguments: [327.0, 342, 354])
    func theTextStaysShort(width: Double) {
        // Every length of ease-in there is, and every kind of beat.
        let kinds = [[pair(200, 206)], [pair(200, 200)], [pair(200, 213)], [pair(200, 230)]]
        var texts: [String: Bool] = [:]
        for minutes in Settings.timerRange.prefix(40) {
            for pairs in kinds + kinds.map({ $0 + $0 }) {
                for ending in [SessionEnding.sleep, .wake] {
                    for easesIn in [false, true] {
                        for (start, end) in [(false, false), (true, false), (false, true), (true, true)] {
                            let settings = settings(minutes: minutes, ending, easesIn: easesIn, startBell: start, endBell: end, pairs)
                            texts[settings.sessionExplanation] = start || end
                        }
                    }
                }
            }
        }
        #expect(texts.count > 200)
        let twoLines = height("A\nA", width: width), threeLines = height("A\nA\nA", width: width)
        for (text, hasBell) in texts {
            #expect(height(text, width: width) < (hasBell ? threeLines : twoLines) + 0.01, "\(text)")
        }
    }
}
