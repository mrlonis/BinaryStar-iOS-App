//
//  WindowControls.swift
//  BinaryStar
//

import SwiftUI
import UIKit

/// The space to leave for the controls that iPadOS draws over an iPhone app's
/// window: three dots at the top left, and buttons to resize and rotate it at
/// the bottom right. All zero on an iPhone.
nonisolated struct WindowControls: Equatable {
    /// Beyond the safe area.
    var top = 0.0
    /// Beyond the safe area.
    var bottom = 0.0
    /// From the right edge of the window.
    var trailing = 0.0

    /// iOS reports the dots, but not the bottom buttons, so these are measured
    /// from screenshots of iPadOS 27.3, and are the same on every size of iPad.
    /// Each is a circle of 48 points, 20 from the edges. They're side by side
    /// when the iPad is upright, and stacked when it's sideways.
    private static let buttonReach = 68.0
}

nonisolated extension WindowControls {
    /// - Parameters:
    ///   - topCorner: How far down iOS says that the top left corner is covered.
    ///   - bottomCorner: How far up it says that the bottom right one is.
    init(topCorner: Double, bottomCorner: Double, safeArea: EdgeInsets, isOnPad: Bool) {
        self.init()
        // An iPhone's rounded corners can count as covered too.
        guard isOnPad else { return }
        top = max(topCorner - safeArea.top, 0)
        // Clear of the buttons in both arrangements, because nothing says which
        // one it is. Above them when they're side by side, and beside them when
        // they're stacked, where the Play button's bar is taller than the rest.
        bottom = max(max(bottomCorner, Self.buttonReach) - safeArea.bottom, 0)
        trailing = Self.buttonReach
    }

    /// - Parameter window: Must fill the safe area, and not move with the result.
    @MainActor init(over window: GeometryProxy) {
        // Before iPadOS 26, the controls are outside the window.
        guard #available(iOS 26, *) else {
            self.init()
            return
        }
        let corners = window.containerCornerInsets
        self.init(
            topCorner: corners.topLeading.height,
            bottomCorner: corners.bottomTrailing.height,
            safeArea: window.safeAreaInsets,
            // The idiom is the iPhone's for an iPhone app, but the model isn't.
            isOnPad: UIDevice.current.model.hasPrefix("iPad")
        )
    }
}
