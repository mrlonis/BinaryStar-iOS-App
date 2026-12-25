//
//  SheetStyle.swift
//  BinaryStar
//

import SwiftUI

// What the Layers and Favorites sheets have in common.

extension TonePair {
    /// Such as "Left 200 · Right 206", with each ear in its own color.
    var coloredText: Text {
        Text("\(Text(leftText).foregroundStyle(.leftEar)) · \(Text(rightText).foregroundStyle(.rightEar))")
    }
}

extension View {
    /// Before iOS 26, toolbar text uses the accent color, which is too dim
    /// against a sheet. Later versions already draw it in white.
    @ViewBuilder func sheetToolbarTint() -> some View {
        if #available(iOS 26, *) { self } else { tint(.primary) }
    }
}
