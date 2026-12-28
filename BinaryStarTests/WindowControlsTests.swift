//
//  WindowControlsTests.swift
//  BinaryStarTests
//

import SwiftUI
import Testing
@testable import BinaryStar

@MainActor
struct WindowControlsTests {
    /// What iOS 27.3 reports on an iPhone 18 Pro, a folded iPhone Duo, and an iPhone SE.
    @Test(arguments: [
        (0.0, 28.0, EdgeInsets(top: 62, leading: 0, bottom: 34, trailing: 0)),
        (8.0, 0.0, EdgeInsets(top: 0, leading: 0, bottom: 34, trailing: 84)),
        (0.0, 0.0, EdgeInsets(top: 20, leading: 0, bottom: 0, trailing: 0)),
    ])
    func nothingMovesOnAnIPhone(topCorner: Double, bottomCorner: Double, safeArea: EdgeInsets) {
        let controls = WindowControls(topCorner: topCorner, bottomCorner: bottomCorner, safeArea: safeArea, isOnPad: false)
        #expect(controls.top == 0 && controls.bottom == 0 && controls.trailing == 0)
    }

    /// At full height, on the 13-inch iPad, and in a window that was made smaller.
    @Test(arguments: [
        (75.0, 12.0, EdgeInsets(top: 32, leading: 0, bottom: 20, trailing: 0)),
        (90.0, 12.0, EdgeInsets(top: 47, leading: 0, bottom: 20, trailing: 0)),
        (53.0, 22.0, EdgeInsets(top: 10, leading: 0, bottom: 10, trailing: 0)),
    ])
    func everythingClearsTheControlsOnAnIPad(topCorner: Double, bottomCorner: Double, safeArea: EdgeInsets) {
        let controls = WindowControls(topCorner: topCorner, bottomCorner: bottomCorner, safeArea: safeArea, isOnPad: true)
        #expect(controls.top == 43)
        #expect(controls.bottom + safeArea.bottom == 68, "Above the buttons when they're side by side")
        #expect(controls.trailing == 68, "Beside them when they're stacked")

        // The rows end above the stack, even with the smaller Play button.
        let bar = PlayButton.compactSize + 2 * 8
        #expect(controls.bottom + safeArea.bottom + bar >= 132)
    }

    /// The dots appear a moment after launch, and the window can be full screen without them.
    @Test func withoutDotsTheTopStays() {
        let controls = WindowControls(
            topCorner: 0, bottomCorner: 0, safeArea: EdgeInsets(top: 32, leading: 0, bottom: 20, trailing: 0), isOnPad: true
        )
        #expect(controls.top == 0 && controls.bottom == 48)
    }

    @Test func aTallerReportFromIOSCounts() {
        let controls = WindowControls(
            topCorner: 75, bottomCorner: 100, safeArea: EdgeInsets(top: 32, leading: 0, bottom: 20, trailing: 0), isOnPad: true
        )
        #expect(controls.bottom == 80)
    }
}
