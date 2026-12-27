//
//  TimerControl.swift
//  BinaryStar
//

import SwiftUI

/// Sets the session timer, chooses how it begins and ends, and shows the time left.
struct TimerControl: View {
    let player: Player
    @Binding var minutes: Int
    @Binding var ending: SessionEnding
    @Binding var easesIn: Bool
    @Binding var startsWithBell: Bool
    @Binding var endsWithBell: Bool
    @Binding var bellSound: BellSound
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
                TimerMenu(
                    minutes: $minutes,
                    easesIn: $easesIn,
                    startsWithBell: $startsWithBell,
                    endsWithBell: $endsWithBell,
                    bellSound: $bellSound,
                    choices: player.settings.timerChoices,
                    player: player
                )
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

    private var endingPicker: some View {
        Picker("When the timer ends", selection: $ending) {
            Text("Sleep").tag(SessionEnding.sleep)
            Text("Wake").tag(SessionEnding.wake)
        }
        .accessibilityIdentifier("Timer ending")
    }
}

/// Chooses the timer's length, from a list or by typing, whether a timed session
/// eases in, and its bells. It also holds the Apple Health switch, for now.
///
/// A picker in the menu style can't hold a switch, so this is a menu that holds
/// everything. While it's closed, it shows a picker like that as its label, only to look
/// exactly like one at every text size.
struct TimerMenu: View {
    @Binding var minutes: Int
    @Binding var easesIn: Bool
    @Binding(projectedValue: .constant(false)) var startsWithBell: Bool
    @Binding(projectedValue: .constant(false)) var endsWithBell: Bool
    @Binding(projectedValue: .constant(.singingBowl)) var bellSound: BellSound
    /// The lengths to list, in minutes.
    var choices = Settings.timerOptions
    /// For the Apple Health switch, which is left out without it.
    var player: Player?

    @State private var isTyping = false
    @State private var typedText = ""

    var body: some View {
        Menu {
            // A picker would get a divider of its own, above Custom….
            ForEach(choices, id: \.self) { option in
                Toggle(isOn: Binding { minutes == option } set: { _ in minutes = option }) { text(for: option) }
            }
            Button("Custom…") {
                typedText = ""
                isTyping = true
            }
            Divider()
            Toggle("Ease in from \(Frequency.text(TonePair.easeInBeat)) Hz", isOn: $easesIn)
                // Only a session with a length has a first part, or an end.
                .disabled(minutes == 0)
                .accessibilityIdentifier("Ease in")
            Toggle("Start bell", isOn: $startsWithBell)
                .disabled(minutes == 0)
                .accessibilityIdentifier("Start bell")
            Toggle("End bell", isOn: $endsWithBell)
                .disabled(minutes == 0)
                .accessibilityIdentifier("End bell")
            if minutes == 0 {
                // iOS never dims a list inside a menu, so a plain item stands in for it.
                Button("Bell sound") {}
                    .disabled(true)
                    .accessibilityIdentifier("Bell sound")
            } else {
                Picker("Bell sound", selection: $bellSound) {
                    ForEach(BellSound.allCases, id: \.self) { Text($0.name).tag($0) }
                }
                .pickerStyle(.menu)
                .accessibilityIdentifier("Bell sound")
            }
            if let player, player.canSaveToHealth {
                Divider()
                SaveToHealthSwitch(player: player)
            }
        } label: {
            Picker("Timer", selection: $minutes) {
                ForEach(choices, id: \.self) { text(for: $0).tag($0) }
            }
            .pickerStyle(.menu)
            // Taps and VoiceOver go to the menu.
            .allowsHitTesting(false)
            // Hiding it isn't enough on iOS 27, which would still find a
            // second button here.
            .accessibilityRepresentation { Color.clear }
        }
        // Otherwise the system may reverse the list when it opens upward.
        .menuOrder(.fixed)
        .accessibilityLabel("Timer, \(minutes == 0 ? "Off" : "\(minutes) minutes")")
        .accessibilityIdentifier("Timer length")
        .alert("Timer length", isPresented: $isTyping) {
            TextField("\(minutes == 0 ? 15 : minutes)", text: $typedText)
                .keyboardType(.numberPad)
            Button("Cancel", role: .cancel) {}
            Button("Set") {
                if let typed = Settings.parseTimerMinutes(typedText) { minutes = typed }
            }
        } message: {
            Text("From \(Settings.timerRange.lowerBound) to \(Settings.timerRange.upperBound) minutes")
        }
        .saveToHealthAlert(for: player)
    }

    private func text(for option: Int) -> some View {
        Text(option == 0 ? "Off" : "\(option) min")
            .accessibilityLabel(option == 0 ? "Off" : "\(option) minutes")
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
