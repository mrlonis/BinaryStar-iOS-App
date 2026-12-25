//
//  LayersButton.swift
//  BinaryStar
//

import SwiftUI

/// Opens the extra pairs of tones, and is filled in while any of them is on.
struct LayersButton: View {
    /// How many extra pairs are on.
    let count: Int
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: count == 0 ? "square.stack" : "square.stack.fill")
                .font(.title2)
                .frame(minWidth: FavoritesButton.minimumSize, minHeight: FavoritesButton.minimumSize)
                .contentShape(.rect)
        }
        .accessibilityLabel("Layers")
        .accessibilityValue(count == 0 ? "Off" : "\(count) extra \(count == 1 ? "pair" : "pairs") on")
        .accessibilityIdentifier("layersButton")
    }
}
