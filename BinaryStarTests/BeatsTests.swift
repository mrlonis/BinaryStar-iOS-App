//
//  BeatsTests.swift
//  BinaryStarTests
//

import SwiftUI
import Testing
import UIKit
@testable import BinaryStar

/// Pairs with these beats, starting from different places and in both directions.
private func beats(_ frequencies: [Double]) -> Beats {
    Beats(zip([200.3, 40.1, 333.7], frequencies).enumerated().map { index, pair in
        index == 1 ? TonePair(left: pair.0 + pair.1, right: pair.0) : TonePair(left: pair.0, right: pair.0 + pair.1)
    })
}

struct BeatsTests {
    struct Example: Sendable {
        let beats: [Double]
        let text: String
        let label: String
        let spoken: String
        /// Only where it differs from the label.
        var spokenLabel: String?
    }

    private static let farApart = "Too far apart for a clear beat"

    @Test(arguments: [
        // One pair is as it always was.
        Example(beats: [6], text: "6 Hz beat", label: "Theta · Deep meditation", spoken: "6 hertz beat"),
        Example(beats: [0], text: "0 Hz beat", label: "No beat", spoken: "0 hertz beat"),
        Example(beats: [959.5], text: "959.5 Hz beat", label: farApart, spoken: "959.5 hertz beat"),
        // Different beats, in order.
        Example(beats: [6, 10], text: "6 + 10 Hz beats", label: "Theta + Alpha",
                spoken: "6 hertz and 10 hertz beats", spokenLabel: "Theta and Alpha"),
        Example(beats: [10, 6], text: "10 + 6 Hz beats", label: "Alpha + Theta",
                spoken: "10 hertz and 6 hertz beats", spokenLabel: "Alpha and Theta"),
        Example(beats: [6, 10, 3], text: "6 + 10 + 3 Hz", label: "Theta + Alpha + Delta",
                spoken: "6 hertz, 10 hertz, and 3 hertz beats", spokenLabel: "Theta, Alpha, and Delta"),
        // Repeats, to a tenth of a Hz.
        Example(beats: [4, 4, 4], text: "4 Hz beat", label: "Theta · Deep meditation", spoken: "4 hertz beat"),
        Example(beats: [6, 10, 6], text: "6 + 10 Hz beats", label: "Theta + Alpha",
                spoken: "6 hertz and 10 hertz beats", spokenLabel: "Theta and Alpha"),
        Example(beats: [6, 6.04], text: "6 Hz beat", label: "Theta · Deep meditation", spoken: "6 hertz beat"),
        Example(beats: [6, 6.1], text: "6 + 6.1 Hz beats", label: "Theta · Deep meditation", spoken: "6 hertz and 6.1 hertz beats"),
        // The same range, and a range that comes back.
        Example(beats: [4, 5, 7.9], text: "4 + 5 + 7.9 Hz", label: "Theta · Deep meditation",
                spoken: "4 hertz, 5 hertz, and 7.9 hertz beats"),
        Example(beats: [6, 10, 7], text: "6 + 10 + 7 Hz", label: "Theta + Alpha",
                spoken: "6 hertz, 10 hertz, and 7 hertz beats", spokenLabel: "Theta and Alpha"),
        Example(beats: [13, 30, 20], text: "13 + 30 + 20 Hz", label: "Beta · Alert",
                spoken: "13 hertz, 30 hertz, and 20 hertz beats"),
        // Pairs with no beat don't count unless they're all like that.
        Example(beats: [0, 6], text: "6 Hz beat", label: "Theta · Deep meditation", spoken: "6 hertz beat"),
        Example(beats: [6, 0, 10], text: "6 + 10 Hz beats", label: "Theta + Alpha",
                spoken: "6 hertz and 10 hertz beats", spokenLabel: "Theta and Alpha"),
        Example(beats: [0, 0, 0], text: "0 Hz beat", label: "No beat", spoken: "0 hertz beat"),
        // Too far apart: some of them, counted by pair, and all of them.
        Example(beats: [6, 30.1], text: "6 + 30.1 Hz beats", label: "One pair is too far apart", spoken: "6 hertz and 30.1 hertz beats"),
        Example(beats: [40, 6, 10], text: "40 + 6 + 10 Hz", label: "One pair is too far apart",
                spoken: "40 hertz, 6 hertz, and 10 hertz beats"),
        Example(beats: [40, 6, 50], text: "40 + 6 + 50 Hz", label: "Two pairs are too far apart",
                spoken: "40 hertz, 6 hertz, and 50 hertz beats"),
        Example(beats: [40, 6, 40], text: "40 + 6 Hz beats", label: "Two pairs are too far apart", spoken: "40 hertz and 6 hertz beats"),
        Example(beats: [40, 50], text: "40 + 50 Hz beats", label: farApart, spoken: "40 hertz and 50 hertz beats"),
        Example(beats: [40, 40, 40], text: "40 Hz beat", label: farApart, spoken: "40 hertz beat"),
        Example(beats: [0, 40], text: "40 Hz beat", label: farApart, spoken: "40 hertz beat"),
    ])
    func wordsForEveryCombination(example: Example) {
        let beats = beats(example.beats)
        #expect(beats.text == example.text)
        #expect(beats.label == example.label)
        #expect(beats.spokenText == example.spoken)
        #expect(beats.spokenLabel == example.spokenLabel ?? example.label)
        let short = example.text.replacing(" beats", with: "").replacing(" beat", with: "")
        #expect(beats.shortText == short)
    }
}

@MainActor
struct BeatReadoutTests {
    /// The screen's width without its margins, for the narrowest and widest test phones.
    private let widths = [327.0, 342, 354]
    private let longest = beats([959.5, 958.5, 957.5].map { min($0, 666) })

    private func height(_ view: some View, width: Double, at size: DynamicTypeSize) -> CGFloat {
        UIHostingController(rootView: view.dynamicTypeSize(size))
            .sizeThatFits(in: CGSize(width: width, height: 10_000)).height
    }

    @Test func layersNeverChangeTheHeightAtOrdinaryTextSizes() {
        let one = beats([6])
        for size in DynamicTypeSize.allCases where !size.isAccessibilitySize {
            for width in widths {
                let expected = height(BeatReadout(beats: one, numberInset: 28), width: width, at: size)
                for layered in [beats([6, 10]), beats([6, 10, 3]), beats([40, 6, 50]), beats([40, 6]), beats([25, 10, 3]), longest] {
                    let actual = height(BeatReadout(beats: layered, numberInset: 28), width: width, at: size)
                    #expect(actual == expected, "\(layered.text), \(layered.label), \(width) points, \(size)")
                }
            }
        }
    }

    /// Two explanations gain a letter or two when there are several pairs.
    @Test func theTimerExplanationKeepsItsHeightAtOrdinaryTextSizes() {
        func text(_ pairs: [TonePair]) -> some View {
            var settings = Settings()
            settings.sound = Sound(left: pairs[0].left, right: pairs[0].right, noiseLevel: 0, noiseType: .pink, extraPairs: Array(pairs.dropFirst()))
            settings.ending = .wake
            return Text(settings.sessionExplanation).font(.footnote)
        }
        for size in DynamicTypeSize.allCases where !size.isAccessibilitySize {
            for width in widths {
                for pair in [TonePair(left: 200, right: 206), TonePair(left: 200, right: 230)] {
                    #expect(height(text([pair]), width: width, at: size) == height(text([pair, pair]), width: width, at: size),
                            "\(width) points, \(size)")
                }
            }
        }
    }

    /// Text that needs a smaller scale than the limit would be cut off.
    @Test func theLongestReadingFitsAtEveryTextSize() {
        let text = "959.5 + 958.5 + 957.5 Hz"
        #expect(Beats([959.5, 958.5, 957.5].map { TonePair(left: 40, right: 40 + $0) }).text == text)
        for size in DynamicTypeSize.allCases {
            let traits = UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(size))
            let points = UIFontMetrics(forTextStyle: .largeTitle).scaledValue(for: BeatReadout.fullSize, compatibleWith: traits)
            let font = UIFont.monospacedDigitSystemFont(ofSize: points, weight: .light)
            let width = (text as NSString).size(withAttributes: [.font: font]).width
            // The buttons are above the number at accessibility sizes, and beside it otherwise.
            let room = size.isAccessibilitySize ? 327.0 : 327 - 2 * 28
            #expect(room / width > BeatReadout.smallestScale * 1.1, "\(size) needs \(room / width)")
        }
    }
}
