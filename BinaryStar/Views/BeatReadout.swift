//
//  BeatReadout.swift
//  BinaryStar
//

import SwiftUI

struct BeatReadout: View {
    let beats: Beats
    /// Room to leave on each side of the number, so that it stays centered.
    var numberInset = 0.0
    /// The longest text with three beats needs 0.32 on the narrowest phone, at
    /// the largest text size.
    static let smallestScale = 0.25
    static let fullSize = 52.0
    static let largeSize = 76.0
    /// Whether to use the large size where there's height for it.
    var canBeLarge = false
    @ScaledMetric(relativeTo: .largeTitle) private var largeSize = largeSize
    @ScaledMetric(relativeTo: .largeTitle) private var size = fullSize
    @ScaledMetric(relativeTo: .largeTitle) private var compactSize = 44

    var body: some View {
        VStack(spacing: 2) {
            ViewThatFits(in: .vertical) {
                if canBeLarge { frequency(size: largeSize) }
                frequency(size: size)
                frequency(size: compactSize)
            }
            .padding(.horizontal, numberInset)
            .alignmentGuide(.beatNumber) { $0[VerticalAlignment.center] }
            Text(beats.label)
                .font(.headline)
                .fontWeight(.regular)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(beats.spokenText), \(beats.spokenLabel)")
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
                Text(beats.text)
                    .font(font)
                    .foregroundStyle(.beat)
                    .lineLimit(1)
                    .minimumScaleFactor(Self.smallestScale)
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
