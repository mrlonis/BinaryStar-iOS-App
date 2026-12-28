//
//  TimerSheet.swift
//  BinaryStar
//

import SwiftUI

/// Chooses how long a session lasts, and how it begins and ends.
struct TimerSheet: View {
    @Bindable var player: Player

    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var isOff: Bool { player.settings.timerMinutes == 0 }
    private var hasBell: Bool { player.settings.startsWithBell || player.settings.endsWithBell }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    LengthChoices(minutes: $player.settings.timerMinutes, choices: player.settings.timerChoices)
                } header: {
                    Text("Length")
                } footer: {
                    if isOff { Text("Plays until you pause. Choose a length to use the options below.") }
                }
                // Only a session with a length has a first part, or an end.
                Group {
                    start
                    end
                    bellSound
                }
                .disabled(isOff)
                SaveToHealthSection(player: player)
            }
            .navigationTitle("Timer")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close") { dismiss() }.sheetToolbarTint()
                }
            }
            .saveToHealthAlert(for: player)
        }
        .preferredColorScheme(.dark)
    }

    private var start: some View {
        Section {
            Toggle(isOn: $player.settings.easesIn) { OptionName("Ease in from \(Frequency.text(TonePair.easeInBeat)) Hz") }
                .accessibilityIdentifier("Ease in")
            Toggle(isOn: $player.settings.startsWithBell) { OptionName("Start bell") }
                .accessibilityIdentifier("Start bell")
        } header: {
            Text("Start")
        } footer: {
            if let text = player.settings.easeInFooter { Text(text) }
        }
        .tint(.accentColor)
    }

    private var end: some View {
        Section {
            // The text in a segmented control doesn't grow, so large sizes get a menu.
            if dynamicTypeSize.isAccessibilitySize {
                // The accent color is too dim here before iOS 26.
                endingPicker.pickerStyle(.menu).tint(.secondary)
            } else {
                endingPicker.pickerStyle(.segmented)
            }
            Toggle(isOn: $player.settings.endsWithBell) { OptionName("End bell") }
                .tint(.accentColor)
                .accessibilityIdentifier("End bell")
        } header: {
            Text("End")
        } footer: {
            if let text = player.settings.endingFooter { Text(text) }
        }
    }

    private var endingPicker: some View {
        Picker("When the timer ends", selection: $player.settings.ending) {
            Text(SessionEnding.sleep.name).tag(SessionEnding.sleep)
            Text(SessionEnding.wake.name).tag(SessionEnding.wake)
        }
        .accessibilityIdentifier("Timer ending")
    }

    private var bellSound: some View {
        Section {
            Group {
                if dynamicTypeSize.isAccessibilitySize {
                    // A picker's own row cuts off a name that needs two lines.
                    Menu {
                        bellSoundPicker
                    } label: {
                        VStack(alignment: .leading) {
                            OptionName("Bell sound")
                            HStack {
                                Text(player.settings.bellSound.name).multilineTextAlignment(.leading)
                                Image(systemName: "chevron.up.chevron.down").imageScale(.small)
                            }
                            .foregroundStyle(Color.secondary)
                        }
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityLabel("Bell sound")
                    .accessibilityValue(player.settings.bellSound.name)
                } else {
                    bellSoundPicker.pickerStyle(.menu).tint(.secondary)
                }
            }
            .disabled(!hasBell)
            .accessibilityIdentifier("Bell sound")
        }
    }

    private var bellSoundPicker: some View {
        Picker(selection: $player.settings.bellSound) {
            ForEach(BellSound.allCases, id: \.self) { Text($0.name).tag($0) }
        } label: {
            OptionName("Bell sound")
        }
    }
}

/// A row's name, dimmed along with its control. A list only dims the control.
private struct OptionName: View {
    let name: String
    @Environment(\.isEnabled) private var isEnabled

    init(_ name: String) {
        self.name = name
    }

    var body: some View {
        Text(name).foregroundStyle(isEnabled ? Color.primary : .secondary)
    }
}

/// A button for each length, and one for typing another.
private struct LengthChoices: View {
    @Binding var minutes: Int
    /// The lengths to list, in minutes.
    let choices: [Int]

    @State private var isTyping = false
    @State private var typedText = ""

    var body: some View {
        ChoiceGrid {
            ForEach(choices, id: \.self) { option in
                let isChosen = option == minutes
                button(option == 0 ? "Off" : "\(option) min", isChosen: isChosen) { minutes = option }
                    .accessibilityLabel(option == 0 ? "Off" : "\(option) minutes")
                    .accessibilityAddTraits(isChosen ? .isSelected : [])
            }
            button("Custom…", isChosen: false) {
                typedText = ""
                isTyping = true
            }
        }
        // With the usual style, a tap anywhere in a list row presses every
        // button in it.
        .buttonStyle(.plain)
        .listRowInsets(EdgeInsets(top: 12, leading: 12, bottom: 12, trailing: 12))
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
    }

    private func button(_ title: String, isChosen: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            // Always as wide as the bold text, so that choosing one can't change the columns.
            Text(title)
                .fontWeight(.semibold)
                .hidden()
                .overlay {
                    Text(title)
                        .fontWeight(isChosen ? .semibold : .regular)
                        .foregroundStyle(isChosen ? .white : .primary)
                        .fixedSize()
                }
                .font(.subheadline)
                .padding(.horizontal, 2)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, minHeight: TapTarget.minimumSize)
                .background(isChosen ? AnyShapeStyle(.chosenLength) : AnyShapeStyle(.fill.tertiary), in: .rect(cornerRadius: 10))
                .contentShape(.rect)
        }
    }
}

#Preview {
    TimerSheet(player: Player())
}
