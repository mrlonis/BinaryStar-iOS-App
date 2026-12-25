//
//  NoiseSliderTests.swift
//  BinaryStarTests
//

import SwiftUI
import Testing
import UIKit
@testable import BinaryStar

@MainActor
struct NoiseSliderTests {
    /// The row as it was before its title became a menu.
    private struct PlainRow: View {
        var body: some View {
            VStack(spacing: 0) {
                HStack {
                    Text("Pink noise").foregroundStyle(.secondary)
                    Spacer()
                    Text(0.2, format: .percent.precision(.fractionLength(0))).monospacedDigit()
                }
                .font(.subheadline)
                Slider(value: .constant(0.2), in: 0...1, step: 0.01)
            }
        }
    }

    private func height(_ row: some View, at size: DynamicTypeSize) -> CGFloat {
        UIHostingController(rootView: row.dynamicTypeSize(size))
            .sizeThatFits(in: CGSize(width: 327, height: 1_000)).height
    }

    /// The iPhone SE has almost no height to spare.
    @Test func theMenuAddsNoHeightAtOrdinaryTextSizes() {
        for size in DynamicTypeSize.allCases where !size.isAccessibilitySize {
            let expected = height(PlainRow(), at: size)
            for type in NoiseType.allCases {
                for isCompact in [false, true] {
                    let row = NoiseSlider(type: .constant(type), level: .constant(1), isCompact: isCompact)
                    #expect(height(row, at: size) == expected, "\(type) at \(size)")
                }
            }
        }
    }
}
