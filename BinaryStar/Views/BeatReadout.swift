//
//  BeatReadout.swift
//  BinaryStar
//

import SwiftUI

struct BeatReadout: View {
    let beat: Beat
    /// Room to leave on each side of the number, so that it stays centered.
    var numberInset = 0.0
    @ScaledMetric(relativeTo: .largeTitle) private var size = 52
    @ScaledMetric(relativeTo: .largeTitle) private var compactSize = 44

    var body: some View {
        VStack(spacing: 2) {
            ViewThatFits(in: .vertical) {
                frequency(size: size)
                frequency(size: compactSize)
            }
            .padding(.horizontal, numberInset)
            .alignmentGuide(.beatNumber) { $0[VerticalAlignment.center] }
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
        let font = Font.system(size: size, weight: .light).monospacedDigit()
        // Full-size text sets the height, so that nothing below moves when a
        // long reading shrinks to fit the width.
        return Text(verbatim: "0")
            .font(font)
            .hidden()
            .frame(maxWidth: .infinity)
            .fixedSize(horizontal: false, vertical: true)
            .overlay {
                Text("\(Frequency.text(beat.frequency)) Hz beat")
                    .font(font)
                    .foregroundStyle(.beat)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
            }
    }
}

extension VerticalAlignment {
    private nonisolated enum BeatNumber: AlignmentID {
        static func defaultValue(in context: ViewDimensions) -> CGFloat { context[VerticalAlignment.center] }
    }

    /// The middle of the big number in `BeatReadout`, ignoring the label below it.
    static let beatNumber = VerticalAlignment(BeatNumber.self)
}
