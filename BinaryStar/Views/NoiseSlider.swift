//
//  NoiseSlider.swift
//  BinaryStar
//

import SwiftUI

struct NoiseSlider: View {
    @Binding var level: Double

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Pink noise").foregroundStyle(.secondary)
                Spacer()
                Text(level, format: .percent.precision(.fractionLength(0))).monospacedDigit()
            }
            .font(.subheadline)

            slider
        }
        // One element for the whole row, so VoiceOver outlines the text too.
        .accessibilityRepresentation {
            slider
                .accessibilityLabel("Pink noise")
                .accessibilityValue(level.formatted(.percent.precision(.fractionLength(0))))
                .accessibilityIdentifier("Noise slider")
        }
    }

    private var slider: some View {
        Slider(value: $level, in: 0...1, step: 0.01)
    }
}
