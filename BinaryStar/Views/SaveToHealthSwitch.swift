//
//  SaveToHealthSwitch.swift
//  BinaryStar
//

import SwiftUI

/// Turns saving listening time to Apple Health on and off.
///
/// Whatever holds it also needs `saveToHealthAlert`. In a menu, that goes on the
/// menu itself, because its content is gone as soon as the switch is tapped.
struct SaveToHealthSwitch: View {
    let player: Player

    var body: some View {
        Toggle("Save to Apple Health", isOn: Binding {
            player.settings.savesToHealth
        } set: { isOn in
            Task { await player.setSavesToHealth(isOn) }
        })
        .accessibilityIdentifier("Save to Apple Health")
    }
}

extension View {
    /// Explains why the switch stayed off.
    func saveToHealthAlert(for player: Player?) -> some View {
        modifier(SaveToHealthAlert(player: player))
    }
}

private struct SaveToHealthAlert: ViewModifier {
    let player: Player?

    func body(content: Content) -> some View {
        content.alert("Can’t save to Apple Health", isPresented: Binding {
            player?.isShowingHealthAlert ?? false
        } set: {
            player?.isShowingHealthAlert = $0
        }) {
            Button("OK") {}
        } message: {
            Text("To allow it, go to Settings > Privacy & Security > Health > Binary Star.")
        }
    }
}
