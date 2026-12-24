//
//  WaveDisplayTests.swift
//  BinaryStarTests
//

import SwiftUI
import Testing
import UIKit
@testable import BinaryStar

@MainActor
struct WaveDisplayTests {
    private func height(offered: CGFloat) -> CGFloat {
        let display = WaveDisplay(traces: WaveTraces(left: 200, right: 206), isPlaying: false)
        return UIHostingController(rootView: display)
            .sizeThatFits(in: CGSize(width: 375, height: offered)).height
    }

    /// Each ear can grow by 12 points and the combined wave by 36.
    @Test func wavesFillSpareHeightUpToTheirLimits() {
        let smallest = height(offered: 0)
        #expect(smallest > 26 + 26 + 44, "The waves and their labels")
        #expect(abs(height(offered: smallest + 30) - (smallest + 30)) < 1, "They take what's offered")
        #expect(abs(height(offered: 2_000) - (smallest + 60)) < 1, "They stop at full size")
    }
}
