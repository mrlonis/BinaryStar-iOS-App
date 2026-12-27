//
//  SaveToHealthSwitch.swift
//  BinaryStar
//

import SwiftUI

/// Turns saving listening time to Apple Health on and off. Empty on a device
/// without Apple Health.
///
/// The sheet that holds it also needs `saveToHealthAlert`.
struct SaveToHealthSection: View {
    let player: Player

    /// Whether the person has turned it on but hasn't answered the permission question.
    ///
    /// The setting only changes with the answer. If that's no, it never changes
    /// at all, and the switch would go on looking on. This does change, which
    /// moves the switch back.
    @State private var isAsking = false

    var body: some View {
        if player.canSaveToHealth {
            Section {
                Toggle("Save to Apple Health", isOn: Binding {
                    player.settings.savesToHealth || isAsking
                } set: { isOn in
                    isAsking = isOn
                    Task {
                        await player.setSavesToHealth(isOn)
                        isAsking = false
                    }
                })
                .tint(.accentColor)
                .accessibilityIdentifier("Save to Apple Health")
            } footer: {
                Text("Saves your listening as Mindful Minutes, with or without a timer. Anything under a minute is skipped.")
            }
        }
    }
}

extension View {
    /// Explains why the switch stayed off. Goes on the content of each sheet that
    /// has the switch, so that only the one on the screen shows it.
    func saveToHealthAlert(for player: Player) -> some View {
        modifier(SaveToHealthAlert(player: player))
    }
}

private struct SaveToHealthAlert: ViewModifier {
    @Bindable var player: Player

    func body(content: Content) -> some View {
        content.alert("Can’t save to Apple Health", isPresented: $player.isShowingHealthAlert) {
            Button("OK") {}
        } message: {
            Text("To allow it, go to Settings > Privacy & Security > Health > Binary Star.")
        }
    }
}
