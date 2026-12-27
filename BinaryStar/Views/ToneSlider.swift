//
//  ToneSlider.swift
//  BinaryStar
//

import SwiftUI

/// Sets how loud all the tones are together. Looks like the noise row below it.
struct ToneSlider: View {
    @Binding var volume: Double

    private var percentage: String {
        volume.formatted(.percent.precision(.fractionLength(0)))
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Tones")
                Spacer()
                Text(percentage).monospacedDigit()
            }
            .font(.subheadline)
            slider
        }
        // VoiceOver gets only the slider, which already says what the text does.
        // It covers the whole row, so that touching the text finds it too.
        .accessibilityRepresentation {
            slider
                .accessibilityLabel("Tone volume")
                .accessibilityInputLabels(["Tones", "Tone volume"])
                .accessibilityValue(percentage)
                .accessibilityIdentifier("Tone slider")
        }
    }

    private var slider: some View {
        Slider(value: $volume, in: Settings.toneVolumeRange, step: 0.01)
    }
}
