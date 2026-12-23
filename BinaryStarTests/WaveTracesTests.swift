//
//  WaveTracesTests.swift
//  BinaryStarTests
//

import Foundation
import Testing
@testable import BinaryStar

struct WaveTracesTests {
    /// Counts complete swells: a rise above halfway, then a fall below it.
    private func visibleSwells(_ traces: WaveTraces, phase: Double = 0) -> Int {
        let heights = (0...10_000).map { traces.envelope(at: Double($0) / 10_000, phase: phase) }
        return zip(heights, heights.dropFirst()).count { $0 >= 0.5 && $1 < 0.5 }
    }

    @Test(arguments: 1...45)
    func swellsMatchTheBeatOverOneSecond(beat: Int) {
        #expect(visibleSwells(WaveTraces(left: 200, right: 200 + Double(beat))) == beat)
        #expect(visibleSwells(WaveTraces(left: 200 + Double(beat), right: 200)) == beat)
    }

    @Test func noBeatAndVeryFastBeatsAreSteadyBands() {
        for right in [200.0, 260, 500, 1_000] {
            let traces = WaveTraces(left: 200, right: right)
            for step in 0...1_000 {
                #expect(traces.envelope(at: Double(step) / 1_000, phase: 0.3) == 1)
            }
        }
    }

    @Test func higherFrequenciesShowMoreCycles() {
        let traces = WaveTraces(left: 200, right: 400)
        #expect(traces.leftCycles == 5)
        #expect(traces.rightCycles == 10)
        #expect(WaveTraces(left: 40, right: 1_000).leftCycles == 1)
        #expect(WaveTraces(left: 40, right: 1_000).rightCycles == 25)
    }

    /// Scrolling makes each point on the screen rise and fall. That must stay
    /// well under three times a second for every setting.
    @Test func nothingFlickersAtAnyFrequency() {
        for frequency in stride(from: 40.0, through: 1_000, by: 0.5) {
            let traces = WaveTraces(left: 40, right: frequency)
            let visible = [traces.leftCycles, traces.rightCycles, min(traces.swells, WaveTraces.maximumSwells), WaveTraces.innerCycles]
            #expect(visible.allSatisfy { $0 * WaveTraces.scrollSpeed < 1.5 })
        }
    }

    @Test func changingFrequencyDoesNotMakeTheTracesLeap() {
        var scroll = WaveScroll()
        for _ in 0..<10_000 { scroll.advance(by: 1.0 / 30, showing: WaveTraces(left: 200, right: 206)) }
        let before = scroll
        scroll.advance(by: 1.0 / 30, showing: WaveTraces(left: 1_000, right: 40))
        for (old, new) in [(before.left, scroll.left), (before.right, scroll.right), (before.inner, scroll.inner)] {
            let movement = abs(new - old)
            #expect(min(movement, 1 - movement) < 0.05)
        }
    }
}
