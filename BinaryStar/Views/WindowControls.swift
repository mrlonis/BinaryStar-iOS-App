//
//  WindowControls.swift
//  BinaryStar
//

import SwiftUI
import UIKit

/// The space to leave for the buttons that iPadOS draws at the top left of a
/// window that isn't full screen: close, minimize, and full screen. Zero on an iPhone.
nonisolated struct WindowControls: Equatable {
    /// Beyond the safe area.
    var top = 0.0
}

nonisolated extension WindowControls {
    /// - Parameter topCorner: How far down iOS says that the top left corner is covered.
    init(topCorner: Double, safeArea: EdgeInsets, isOnPad: Bool) {
        // An iPhone's rounded corners can count as covered too.
        self.init(top: isOnPad ? max(topCorner - safeArea.top, 0) : 0)
    }

    /// - Parameter window: Must fill the safe area, and not move with the result.
    @MainActor init(over window: GeometryProxy) {
        // Before iPadOS 26, there are no such buttons.
        guard #available(iOS 26, *) else {
            self.init()
            return
        }
        self.init(
            topCorner: window.containerCornerInsets.topLeading.height,
            safeArea: window.safeAreaInsets,
            isOnPad: UIDevice.current.userInterfaceIdiom == .pad
        )
    }
}
