//
//  SettingsSheet.swift
//  BinaryStar
//

import SwiftUI

/// What applies to the whole app.
struct SettingsSheet: View {
    let player: Player

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                SaveToHealthSection(player: player)
                Section {
                    LabeledContent("Version", value: Self.version)
                        .accessibilityElement(children: .combine)
                }
            }
            .navigationTitle("Settings")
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

    private static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    }
}

/// Opens the settings.
struct SettingsButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "gearshape")
                .font(.title2)
                .frame(minWidth: FavoritesButton.minimumSize, minHeight: FavoritesButton.minimumSize)
                .contentShape(.rect)
        }
        .accessibilityLabel("Settings")
        .accessibilityIdentifier("settingsButton")
    }
}

#Preview {
    SettingsSheet(player: Player())
}
