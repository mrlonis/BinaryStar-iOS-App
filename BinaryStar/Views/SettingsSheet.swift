//
//  SettingsSheet.swift
//  BinaryStar
//

import AppIntents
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
                    ShortcutsLink()
                        .shortcutsLinkStyle(.darkOutline)
                        .frame(maxWidth: .infinity)
                } footer: {
                    Text("Say “Start Binary Star” to Siri, or name a favorite or a length. To use both at once, make your own shortcut.")
                }
                Section {
                    PrivacyPolicyLink()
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

/// Opens the policy in the browser. The page is `docs/privacy.html` in this repo.
private struct PrivacyPolicyLink: View {
    private static let address = URL(string: "https://mrlonis.github.io/BinaryStar-iOS-App/privacy.html")!

    var body: some View {
        Link(destination: Self.address) {
            HStack {
                Text("Privacy Policy")
                Spacer()
                Image(systemName: "arrow.up.right")
                    .imageScale(.small)
                    .accessibilityHidden(true)
            }
            .contentShape(.rect)
        }
        // On its own, it's too dim against a sheet's rows.
        .tint(.accentText.mix(with: .white, by: 0.25))
        // It's also a button by default, and VoiceOver would say both.
        .accessibilityRemoveTraits(.isButton)
    }
}

/// Opens the settings.
struct SettingsButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "gearshape")
                .font(.title2)
                .frame(minWidth: TapTarget.minimumSize, minHeight: TapTarget.minimumSize)
                .contentShape(.rect)
        }
        .accessibilityLabel("Settings")
        .accessibilityIdentifier("settingsButton")
    }
}

#Preview {
    SettingsSheet(player: Player())
}
