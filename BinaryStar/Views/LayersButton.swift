//
//  LayersButton.swift
//  BinaryStar
//

import SwiftUI

/// Opens the extra pairs of tones, and is filled in while any of them is on.
struct LayersButton: View {
    /// How many extra pairs are on.
    let count: Int
    /// Whether to show a sign that some tones are too close together.
    let hasCloseTones: Bool
    let action: () -> Void

    /// Grows along with the symbol.
    @ScaledMetric(relativeTo: .title2) private var signSize = 12

    var body: some View {
        Button(action: action) {
            Image(systemName: count == 0 ? "square.stack" : "square.stack.fill")
                .font(.title2)
                .overlay(alignment: .topTrailing) { sign }
                .frame(minWidth: FavoritesButton.minimumSize, minHeight: FavoritesButton.minimumSize)
                .contentShape(.rect)
        }
        .accessibilityLabel("Layers")
        .accessibilityValue(value)
        .accessibilityIdentifier("layersButton")
    }

    private var value: String {
        guard count > 0 else { return "Off" }
        return "\(count) extra \(count == 1 ? "pair" : "pairs") on\(hasCloseTones ? ", some tones too close" : "")"
    }

    private var sign: some View {
        Image(systemName: "exclamationmark.circle.fill")
            .font(.system(size: signSize, weight: .bold))
            .symbolRenderingMode(.palette)
            .foregroundStyle(.black, .white)
            // A gap in the color of the screen, so that it stands out from the symbol.
            .padding(signSize / 8)
            .background(.black, in: .circle)
            .opacity(hasCloseTones ? 1 : 0)
            .animation(nil, value: hasCloseTones)
            .accessibilityHidden(true)
    }
}
