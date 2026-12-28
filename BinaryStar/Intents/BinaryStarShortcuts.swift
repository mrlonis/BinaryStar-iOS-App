//
//  BinaryStarShortcuts.swift
//  BinaryStar
//

import AppIntents

/// What people can say to Siri without setting anything up.
///
/// Every phrase must include the app's name, and can hold only one parameter.
nonisolated struct BinaryStarShortcuts: AppShortcutsProvider {
    static let shortcutTileColor = ShortcutTileColor.purple

    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: StartSessionIntent(),
            phrases: [
                "Start \(.applicationName)",
                "Start a session in \(.applicationName)",
                "Start \(\.$favorite) in \(.applicationName)",
                "Play \(\.$favorite) in \(.applicationName)",
            ],
            shortTitle: "Start",
            systemImageName: "play.fill"
        )
        AppShortcut(
            intent: StartSessionIntent(),
            phrases: [
                "Start \(\.$length) in \(.applicationName)",
                "Start a \(\.$length) session in \(.applicationName)",
            ],
            shortTitle: "Timed Session",
            systemImageName: "timer"
        )
        AppShortcut(
            intent: StopSessionIntent(),
            phrases: [
                "Stop \(.applicationName)",
                "End my session in \(.applicationName)",
            ],
            shortTitle: "Stop",
            systemImageName: "stop.fill"
        )
    }
}
