//
//  BeatReadout.swift
//  BinaryStar
//

import SwiftUI

struct BeatReadout: View {
    let beat: Beat
    @ScaledMetric(relativeTo: .largeTitle) private var size = 52

    var body: some View {
        VStack(spacing: 2) {
            Text("\(Frequency.text(beat.frequency)) Hz beat")
                .font(.system(size: size, weight: .light).monospacedDigit())
                .foregroundStyle(.beat)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            Text(beat.label)
                .font(.headline)
                .fontWeight(.regular)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(Frequency.spokenText(beat.frequency)) beat, \(beat.label)")
        .accessibilityIdentifier("Beat")
    }
}
