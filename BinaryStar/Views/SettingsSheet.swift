//
//  SettingsSheet.swift
//  BinaryStar
//

import AppIntents
import SwiftUI

/// What applies to the whole app.
struct SettingsSheet: View {
    let player: Player
    @State var isShowingEmailAlert = false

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
                    EmailSupportButton(player: player, isShowingAlert: $isShowingEmailAlert)
                    PrivacyPolicyLink()
                    LabeledContent("Version", value: Bundle.main.version)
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
            .emailSupportAlert(isPresented: $isShowingEmailAlert)
        }
        .preferredColorScheme(.dark)
    }
}

extension Bundle {
    /// Such as "1.0.0".
    var version: String { object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "" }
}

/// Opens the policy in the browser. The page is `docs/privacy.html` in this repo.
private struct PrivacyPolicyLink: View {
    private static let address = URL(string: "https://mrlonis.github.io/BinaryStar-iOS-App/privacy.html")!

    var body: some View {
        Link(destination: Self.address) {
            LinkRowLabel(title: "Privacy Policy", symbol: "arrow.up.right")
        }
        .linkRowStyle()
    }
}

/// A row that leaves the app, with a symbol for where it goes.
struct LinkRowLabel: View {
    let title: String
    let symbol: String

    var body: some View {
        HStack {
            Text(title)
            Spacer()
            Image(systemName: symbol)
                .imageScale(.small)
                .accessibilityHidden(true)
        }
        .contentShape(.rect)
    }
}

extension View {
    /// For the link or button around a `LinkRowLabel`.
    func linkRowStyle() -> some View {
        // On its own, the tint is too dim against a sheet's rows.
        tint(.accentText.mix(with: .white, by: 0.25))
            // Links are also buttons by default, and VoiceOver would say both.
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
