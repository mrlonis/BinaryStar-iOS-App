//
//  WindowControlsTests.swift
//  BinaryStarTests
//

import SwiftUI
import Testing
@testable import BinaryStar

struct WindowControlsTests {
    /// What iOS 27.3 reports on an iPhone 18 Pro, a folded iPhone Duo (just after
    /// launch, and then for good), an unfolded one, and an iPhone SE.
    @Test(arguments: [
        (0.0, EdgeInsets(top: 62, leading: 0, bottom: 34, trailing: 0)),
        (8.0, EdgeInsets(top: 0, leading: 0, bottom: 34, trailing: 84)),
        (55.0, EdgeInsets(top: 0, leading: 0, bottom: 34, trailing: 84)),
        (0.0, EdgeInsets(top: 20, leading: 0, bottom: 0, trailing: 0)),
    ])
    func nothingMovesOnAnIPhone(topCorner: Double, safeArea: EdgeInsets) {
        #expect(WindowControls(topCorner: topCorner, safeArea: safeArea, isOnPad: false).top == 0)
    }

    /// What iPadOS 27.3 reports for a native app in a window as tall as the screen.
    @Test func everythingClearsTheWindowButtonsOnAnIPad() {
        let safeArea = EdgeInsets(top: 32, leading: 0, bottom: 20, trailing: 0)
        #expect(WindowControls(topCorner: 75, safeArea: safeArea, isOnPad: true).top == 43)
    }

    @Test(arguments: [0.0, 12, 32])
    func nothingMovesInFullScreen(topCorner: Double) {
        let safeArea = EdgeInsets(top: 32, leading: 0, bottom: 20, trailing: 0)
        #expect(WindowControls(topCorner: topCorner, safeArea: safeArea, isOnPad: true).top == 0)
    }
}
