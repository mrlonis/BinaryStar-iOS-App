//
//  BeatReadout.swift
//  BinaryStar
//

import SwiftUI

struct BeatReadout: View {
    let beat: Beat
    @ScaledMetric(relativeTo: .largeTitle) private var size = 52
    @ScaledMetric(relativeTo: .largeTitle) private var compactSize = 44

    var body: some View {
        VStack(spacing: 2) {
            ViewThatFits(in: .vertical) {
                frequency(size: size)
                frequency(size: compactSize)
            }
            Text(beat.label)
                .font(.headline)
                .fontWeight(.regular)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(Frequency.spokenText(beat.frequency)) beat, \(beat.label)")
        .accessibilityIdentifier("Beat")
    }

    private func frequency(size: CGFloat) -> some View {
        Text("\(Frequency.text(beat.frequency)) Hz beat")
            .font(.system(size: size, weight: .light).monospacedDigit())
            .foregroundStyle(.beat)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            // Lets the text shrink to fit the width, but never the height.
            .fixedSize(horizontal: false, vertical: true)
    }
}
