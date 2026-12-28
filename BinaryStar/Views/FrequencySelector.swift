//
//  FrequencySelector.swift
//  BinaryStar
//

import SwiftUI

/// Chooses one ear's frequency by slider, by button, or by typing.
struct FrequencySelector: View {
    let title: String
    let color: Color
    /// Tells VoiceOver which pair this belongs to. Nil on the main screen, which has only one.
    var pairName: String?
    @Binding var frequency: Double

    @State private var isTyping = false
    @State private var typedText = ""

    /// Such as "Left ear", or "Second pair, left ear".
    private var fullTitle: String {
        pairName.map { "\($0), \(title.lowercased())" } ?? title
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                stepButton("minus", by: -Frequency.buttonStep, label: "Lower \(fullTitle.lowercased()) by half a hertz")
                readout
                stepButton("plus", by: Frequency.buttonStep, label: "Raise \(fullTitle.lowercased()) by half a hertz")
            }
            slider
        }
        .tint(color)
        .alert("\(fullTitle) frequency", isPresented: $isTyping) {
            TextField(Frequency.text(frequency), text: $typedText)
                .keyboardType(.decimalPad)
            Button("Cancel", role: .cancel) {}
            Button("Set") {
                if let typed = Frequency.parse(typedText) { frequency = typed }
            }
        } message: {
            Text("From \(Frequency.text(Frequency.range.lowerBound)) to \(Frequency.text(Frequency.range.upperBound)) Hz")
        }
    }

    private var readout: some View {
        Button {
            typedText = ""
            isTyping = true
        } label: {
            VStack(spacing: 0) {
                Text(title)
                    .font(.subheadline)
                    .foregroundStyle(color)
                Text("\(Frequency.text(frequency)) Hz")
                    .font(.title.weight(.medium).monospacedDigit())
            }
            .frame(maxWidth: .infinity)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(fullTitle), \(Frequency.spokenText(frequency))")
        .accessibilityHint("Lets you type an exact frequency.")
        .accessibilityIdentifier("\(fullTitle) readout")
    }

    private var slider: some View {
        Slider(
            value: Binding(
                get: { Frequency.sliderPosition(of: frequency) },
                set: { frequency = Frequency.value(atSliderPosition: $0) }
            )
        )
        .accessibilityLabel("\(fullTitle) frequency")
        .accessibilityValue(Frequency.spokenText(frequency))
        // A slider normally moves by a tenth of its width, which is far too
        // coarse here, so a VoiceOver swipe moves to the next whole Hz.
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: frequency = frequency.rounded(.down) + 1
            case .decrement: frequency = frequency.rounded(.up) - 1
            @unknown default: break
            }
        }
        .accessibilityIdentifier("\(fullTitle) slider")
    }

    private func stepButton(_ symbol: String, by step: Double, label: String) -> some View {
        Button {
            frequency += step
        } label: {
            Image(systemName: symbol)
                .font(.title3)
                .frame(minWidth: 48, minHeight: 48)
                .contentShape(.rect)
        }
        .buttonRepeatBehavior(.enabled)
        .accessibilityLabel(label)
        // VoiceOver reads out a value that changes, so each tap is heard.
        .accessibilityValue(Frequency.spokenText(frequency))
        .accessibilityIdentifier("\(fullTitle) \(symbol)")
    }
}
