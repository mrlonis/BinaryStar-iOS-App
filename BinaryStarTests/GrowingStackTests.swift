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
}
