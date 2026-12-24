//
//  TimerControl.swift
//  BinaryStar
//

import SwiftUI

/// Sets the session timer, chooses how it ends, and shows the time left.
struct TimerControl: View {
    let player: Player
    @Binding var minutes: Int
    @Binding var ending: SessionEnding
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(spacing: 8) {
            // Side by side at ordinary text sizes, and stacked at large ones.
            let isStacked = dynamicTypeSize >= .xxLarge
            let layout = isStacked
                ? AnyLayout(VStackLayout(alignment: .leading))
                : AnyLayout(HStackLayout())
            layout {
                status
                    .frame(maxWidth: .infinity, alignment: .leading)
                lengthPicker
            }
            // Without this, the row stays too tall after going back to a smaller text size.
            .id(isStacked)

            if minutes > 0 {
                // The text in a segmented control doesn't grow, so large sizes get a menu.
                if dynamicTypeSize.isAccessibilitySize {
                    endingPicker
                        .pickerStyle(.menu)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    endingPicker.pickerStyle(.segmented)
                }

                Text(explanation)
                    .accessibilityIdentifier("Timer explanation")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    /// Moves to more lines when the text is too large for one, so that words never break.
    private var status: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                title
                timeLeft
                resetButton
            }
            VStack(alignment: .leading) {
                title
                HStack(spacing: 12) {
                    timeLeft
                    resetButton
                }
            }
            VStack(alignment: .leading) {
                title
                timeLeft
                resetButton
            }
        }
        .font(.subheadline)
    }

    private var title: some View {
        Text("Timer")
            .foregroundStyle(.secondary)
    }

    @ViewBuilder private var timeLeft: some View {
        if let seconds = player.secondsRemaining, player.isTimerRunning {
            let time = Duration.seconds(seconds)
            Text("\(time.formatted(.time(pattern: .minuteSecond))) left")
                .monospacedDigit()
                .accessibilityLabel("\(time.formatted(.units(allowed: [.minutes, .seconds], width: .wide))) left")
                .accessibilityIdentifier("Time left")
        }
    }

    @ViewBuilder private var resetButton: some View {
        if player.isTimerRunning, !player.isPlaying {
            Button("Reset", action: player.resetTimer)
                .contentShape([.interaction, .accessibility], TapTarget())
                .accessibilityLabel("Reset timer")
        }
    }

    private var lengthPicker: some View {
        Picker("Timer", selection: $minutes) {
            ForEach(Settings.timerOptions, id: \.self) { option in
                Text(option == 0 ? "Off" : "\(option) min")
                    .accessibilityLabel(option == 0 ? "Off" : "\(option) minutes")
                    .tag(option)
            }
        }
        .pickerStyle(.menu)
        .accessibilityIdentifier("Timer length")
    }

    private var endingPicker: some View {
        Picker("When the timer ends", selection: $ending) {
            Text("Sleep").tag(SessionEnding.sleep)
            Text("Wake").tag(SessionEnding.wake)
        }
        .accessibilityIdentifier("Timer ending")
    }

    private var explanation: String {
        switch ending {
        case .sleep:
            "Fades to silence over the last 2 minutes."
        case .wake where player.settings.tones.atWake == player.settings.tones:
            "Fades out over the last 10 seconds. The beat is already 16 Hz or faster."
        case .wake:
            "Widens the beat to 16 Hz over the last 3 minutes, then fades out."
        }
    }
}

/// Reaches past a small control's edges to make it at least 44 points each
/// way. Unlike a frame or padding, this doesn't affect the layout.
private nonisolated struct TapTarget: Shape {
    private static let minimumSize = 44.0

    func path(in rect: CGRect) -> Path {
        Path(rect.insetBy(
            dx: min(rect.width - Self.minimumSize, 0) / 2,
            dy: min(rect.height - Self.minimumSize, 0) / 2
        ))
    }
}
