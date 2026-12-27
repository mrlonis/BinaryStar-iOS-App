//
//  GrowingStackTests.swift
//  BinaryStarTests
//

import SwiftUI
import Testing
import UIKit
@testable import BinaryStar

@MainActor
struct GrowingStackTests {
    /// Three rows: one of 100 points that can shrink to 90, one that grows from
    /// 50 to 80, and one that never changes. With spacing, they need 220 points.
    private func height(filling height: CGFloat, compact: Bool = true) -> CGFloat {
        let stack = GrowingStack(
            spacing: 10,
            height: height,
            compact: compact ? .init(spacing: 5, extraHeight: 12) : nil
        ) {
            Color.clear.frame(minHeight: 90, idealHeight: 100, maxHeight: 100)
            Color.clear.frame(minHeight: 50, idealHeight: 50, maxHeight: 80)
            Color.clear.frame(height: 50)
        }
        return UIHostingController(rootView: stack).sizeThatFits(in: CGSize(width: 300, height: 1_000)).height
    }

    @Test func rowsThatFitAreNeverCompacted() {
        #expect(height(filling: 220) == 220)
        #expect(height(filling: 235) == 235, "The middle row grows")
        #expect(height(filling: 1_000) == 250, "It stops at full size")
    }

    @Test func rowsThatDoNotFitGetCompacted() {
        #expect(height(filling: 215) == 227, "They fit, so the middle row fills what's left")
        #expect(height(filling: 150) == 200, "They still don't fit, so nothing shrinks further")
        #expect(height(filling: 215, compact: false) == 220)
    }

    /// With one row that can shrink from 50 points to 40 and also grow to 100,
    /// they need 220 points, or 190 when compacted.
    @Test func aRowThatShrinksCanGrowAllTheWayBack() {
        func height(filling height: CGFloat) -> CGFloat {
            let stack = GrowingStack(spacing: 10, height: height, compact: .init(spacing: 5, extraHeight: 12)) {
                Color.clear.frame(minHeight: 90, idealHeight: 100, maxHeight: 100)
                Color.clear.frame(minHeight: 40, idealHeight: 50, maxHeight: 100)
                Color.clear.frame(height: 50)
            }
            return UIHostingController(rootView: stack).sizeThatFits(in: CGSize(width: 300, height: 1_000)).height
        }
        // The system rounds the total up to a whole pixel.
        func isFilled(_ filling: CGFloat, extra: CGFloat) -> Bool {
            (-0.01..<0.51).contains(height(filling: filling) - filling - extra)
        }
        #expect(height(filling: 150) == 190, "They still don't fit, so they stay as small as they get")
        for filling in stride(from: CGFloat(178), to: 220, by: 0.5) {
            #expect(isFilled(filling, extra: 12), "Compact, and it fills all of the height")
        }
        for filling in stride(from: CGFloat(220), through: 270, by: 0.5) {
            #expect(isFilled(filling, extra: 0), "Not compact")
        }
        #expect(height(filling: 300) == 270, "It stops at full size")
    }

    /// The main screen calls itself tight while its rows are taller than the space
    /// that a full-size Play button leaves. If compact rows could come out shorter
    /// than that, it would switch back and forth.
    @Test(arguments: [1, 3, 6])
    func theMainScreensRowsAreNeverCompactAndShort(otherRows: Int) {
        func height(filling height: CGFloat) -> CGFloat {
            let rows = GrowingStack(spacing: 12, height: height, compact: .init(spacing: 8, extraHeight: 12)) {
                BeatReadout(beats: Beats([Beat(left: 200, right: 206)]))
                WaveDisplay(traces: WaveTraces(left: 200, right: 206), isPlaying: false)
                ForEach(0..<otherRows, id: \.self) { _ in Color.clear.frame(height: 50) }
            }
            return UIHostingController(rootView: rows).sizeThatFits(in: CGSize(width: 327, height: 10_000)).height
        }
        let smallest = height(filling: 0), largest = height(filling: 5_000)
        #expect(largest - smallest > 120)
        var compactCount = 0
        for filling in stride(from: smallest - 12, through: largest, by: 0.5) {
            let height = height(filling: filling)
            // The system rounds the total up to a whole pixel.
            let isFilled = (-0.01..<0.51).contains(height - filling)
            let isFilledWithoutTheBigButton = (-0.01..<0.51).contains(height - filling - 12)
            #expect(isFilled || isFilledWithoutTheBigButton, "\(height) points in \(filling)")
            if isFilledWithoutTheBigButton { compactCount += 1 }
        }
        #expect(compactCount > 100)
    }
}
