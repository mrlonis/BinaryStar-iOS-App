//
//  AudioAlert.swift
//  BinaryStar
//

import SwiftUI

extension View {
    /// Says that audio couldn't start.
    ///
    /// The lock screen or headphones can start it while a sheet is open, and a
    /// view can't show an alert from behind a sheet. So this goes on the main
    /// screen and on every sheet, and only the one in front shows it.
    func audioAlert(for player: Player, isInFront: Bool) -> some View {
        alert("Audio couldn’t start", isPresented: Binding {
            player.isShowingAudioAlert && isInFront
        } set: { _ in
            // Only the button counts. A closing sheet also sets this, and would
            // lose an alert that nobody has seen.
        }) {
            Button("OK") { player.isShowingAudioAlert = false }
        } message: {
            Text("A phone call or another app may be using it.")
        }
    }
}
