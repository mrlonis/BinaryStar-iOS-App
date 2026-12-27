//
//  NoiseSlider.swift
//  BinaryStar
//

import SwiftUI

/// Chooses the sound behind the tones, and how loud it is.
struct NoiseSlider: View {
    @Binding var type: NoiseType
    @Binding var level: Double
    /// Whether the rows are closer together than usual.
    var isCompact = false
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// The accent color doesn't stand out enough from black for smaller text.
    @ScaledMetric(relativeTo: .body) private var menuTextSize = 18

    private var percentage: String {
        level.formatted(.percent.precision(.fractionLength(0)))
    }

    var body: some View {
        VStack(spacing: 0) {
            title
                .font(.subheadline)
                // Where the menu and the slider overlap, taps go to the menu.
                .zIndex(1)

            Slider(value: $level, in: 0...1, step: 0.01)
                .accessibilityLabel(type.name)
                // So that for Voice Control, the name means only the menu.
                .accessibilityInputLabels(["Noise volume"])
                .accessibilityValue(percentage)
                .accessibilityIdentifier("Noise slider")
        }
    }

    /// Moves the percentage to its own line if large text doesn't fit on one.
    @ViewBuilder private var title: some View {
        let sideBySide = HStack {
            menu
            Spacer()
            percentageText
        }
        if dynamicTypeSize.isAccessibilitySize {
            ViewThatFits(in: .horizontal) {
                sideBySide
                VStack(alignment: .leading, spacing: 0) {
                    menu
                    percentageText
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        } else {
            sideBySide
        }
    }

    /// Taller than its text, without making the row any taller.
    ///
    /// The sliders above and below are too close for the usual 44 points, and
    /// must stay easy to drag. So the menu is only 28 points tall, and reaches
    /// up into the space above the row. In the compact layout, that also takes 1
    /// point of each slider's empty edge.
    ///
    /// A menu ignores taps outside its own frame, whatever its content shape is.
    /// So hidden text sets the size of the row, and the real menu floats over it.
    ///
    /// The menu's text is larger than the rest of the row, for contrast. At
    /// accessibility sizes the row's own text is large enough, and has to fit.
    private var menu: some View {
        let reachBelow = isCompact ? 1.0 : 0
        let isAccessibilitySize = dynamicTypeSize.isAccessibilitySize
        return menuLabel
            .hidden()
            .overlay(alignment: .bottomLeading) {
                Menu {
                    Picker("Noise type", selection: $type) {
                        ForEach(NoiseType.allCases, id: \.self) { type in
                            Text(type.name).tag(type)
                        }
                    }
                } label: {
                    menuLabel
                        .font(isAccessibilitySize ? .subheadline : .system(size: menuTextSize))
                        .fixedSize(horizontal: !isAccessibilitySize, vertical: false)
                        // Puts the larger text on the same line as the percentage.
                        .offset(y: isAccessibilitySize ? 0 : 1)
                        .padding(.bottom, reachBelow)
                        .frame(minWidth: 44, minHeight: 28, alignment: .bottomLeading)
                        .contentShape(.rect)
                }
                // Otherwise the system may reverse the list when it opens upward.
                .menuOrder(.fixed)
                .alignmentGuide(.bottom) { $0[.bottom] - reachBelow }
                .accessibilityLabel("Noise type")
                .accessibilityInputLabels([type.name, "Noise type"])
                .accessibilityValue(type.name)
                .accessibilityIdentifier("Noise type")
            }
    }

    private var menuLabel: some View {
        HStack(spacing: 5) {
            Text(type.name)
            Image(systemName: "chevron.up.chevron.down")
                .imageScale(.small)
        }
        .foregroundStyle(.tint)
    }

    /// Hidden from VoiceOver, because the slider already says it.
    private var percentageText: some View {
        Text(percentage)
            .monospacedDigit()
            .accessibilityHidden(true)
    }
}
