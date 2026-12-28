//
//  BinaryStarApp.swift
//  BinaryStar
//
//  Created by Matthew Lonis on 12/22/26.
//

import AppIntents
import SwiftUI

@main
struct BinaryStarApp: App {
    private let player: Player
    private let favorites: Favorites
    private let ageCheck = AgeCheck()

    /// iOS can launch the app without a screen, just to run an action. So the
    /// objects that actions use are ready before any view is.
    init() {
        let player = Player()
        let favorites = Favorites()
        self.player = player
        self.favorites = favorites
        AppDependencyManager.shared.add(dependency: player)
        AppDependencyManager.shared.add(dependency: favorites)
        BinaryStarShortcuts.updateAppShortcutParameters()
    }

    var body: some Scene {
        WindowGroup {
            ContentView(player: player, favorites: favorites, ageCheck: ageCheck)
                .modifier(ShortcutUpdates(player: player, favorites: favorites))
                .modifier(SystemAgeRangeProvider())
        }
    }
}

/// Tells Siri about new and renamed favorites, and a new custom length. It
/// doesn't know them until then.
private struct ShortcutUpdates: ViewModifier {
    let player: Player
    let favorites: Favorites

    func body(content: Content) -> some View {
        content
            .onChange(of: favorites.all) { BinaryStarShortcuts.updateAppShortcutParameters() }
            // Also at first, because an action may have changed it before there was a screen.
            .onChange(of: player.settings.customTimerMinutes, initial: true) {
                BinaryStarShortcuts.updateAppShortcutParameters()
            }
    }
}
