//
//  TimerControl.swift
//  BinaryStar
//

import SwiftUI

/// The timer's row on the main screen, with the time left, and what the session
/// will do. The Timer sheet has the choices.
struct TimerControl: View {
    let player: Player
    /// Opens the Timer sheet.
    let open: () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var minutes: Int { player.settings.timerMinutes }
    private var shortLength: String { minutes == 0 ? "Off" : "\(minutes) min" }
    private var spokenLength: String { minutes == 0 ? "Off" : "\(minutes) minutes" }

    var body: some View {
        VStack(spacing: 8) {
            row
            if minutes > 0 {
                Text(player.settings.sessionExplanation)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    // Set on the text itself, this would make the accessibility
                    // audit measure the longer spoken words, and call them clipped.
                    .accessibilityLabel(player.settings.spokenSessionExplanation)
                    .accessibilityIdentifier("Timer explanation")
            }
        }
    }

    private var row: some View {
        let isStacked = dynamicTypeSize >= .xxLarge
        let layout = AnyLayout.row(isStacked: isStacked)
        return layout {
            status
                .frame(maxWidth: .infinity, alignment: .leading)
            lengthButton
        }
        // All of the row opens the sheet, except for Reset.
        .contentShape(.interaction, TapTarget())
        .onTapGesture(perform: open)
        // Without this, the row stays too tall after going back to a smaller text size.
        .id(isStacked)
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
                .accessibilityAddTraits(.updatesFrequently)
                .accessibilityIdentifier("Time left")
        }
    }

    @ViewBuilder private var resetButton: some View {
        if player.isTimerRunning, !player.isPlaying {
            Button("Reset", action: player.resetTimer)
                .tint(.accentText)
                .contentShape([.interaction, .accessibility], TapTarget())
                .accessibilityLabel("Reset timer")
        }
    }

    private var lengthButton: some View {
        Button(action: open) {
            HStack(spacing: 5) {
                Text(shortLength)
                Image(systemName: "chevron.right")
                    .imageScale(.small)
            }
            .fixedSize()
            // As tall as a picker in the menu style.
            .padding(.vertical, 7)
        }
        .contentShape([.interaction, .accessibility], TapTarget())
        .tint(.accentText)
        .accessibilityLabel("Timer, \(spokenLength)")
        .accessibilityInputLabels(["Timer", shortLength, spokenLength])
        .accessibilityIdentifier("Timer length")
    }
}
