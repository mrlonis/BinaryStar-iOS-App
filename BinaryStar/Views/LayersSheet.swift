//
//  LayersSheet.swift
//  BinaryStar
//

import SwiftUI

/// Adds a second and a third pair of tones to the one on the main screen.
///
/// Shows the settings, not the live tones, which drift during an ease-in and a
/// Wake ending.
struct LayersSheet: View {
    @Bindable var player: Player

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        NavigationStack {
            List {
                Section { firstPair }
                section(for: .second)
                section(for: .third)
            }
            .navigationTitle("Layers")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close") { dismiss() }.sheetToolbarTint()
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    /// Only for reference. The main screen is where it changes.
    private var firstPair: some View {
        let tones = player.settings.tones
        return VStack(alignment: .leading) {
            PairTitle(name: "First pair", tones: tones)
            tones.coloredText
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("First pair, \(tones.spokenText), \(Beats([tones]).spokenText)")
    }

    private func section(for position: ExtraPair.Position) -> some View {
        let pair = player.settings[position]
        return Section {
            Toggle(isOn: isOn(position)) {
                PairTitle(name: position.name, tones: pair.playing)
            }
            .tint(.accentColor)
            .accessibilityLabel(position.name)
            .accessibilityValue(pair.playing.map { "On, \(Beats([$0]).spokenText)" } ?? "Off")
            .accessibilityIdentifier("\(position.name) switch")
            .listRowSeparator(.hidden)

            if let tones = pair.playing {
                VStack(spacing: 12) {
                    FrequencySelector(
                        title: "Left ear", color: .leftEar, pairName: position.name,
                        frequency: frequency(\.left, of: position, now: tones)
                    )
                    FrequencySelector(
                        title: "Right ear", color: .rightEar, pairName: position.name,
                        frequency: frequency(\.right, of: position, now: tones)
                    )
                }
                // With the usual style, a tap anywhere in a list row presses
                // every button in it.
                .buttonStyle(.borderless)
                .listRowSeparator(.hidden)
            }
            if player.settings.hasCloseTones(position) {
                warning(for: position)
            }
        } footer: {
            if position == .third {
                Text("Every pair plays at the same volume. The waves on the main screen show the first pair.")
            }
        }
    }

    /// A list row of its own, because the list can't animate a change in a row's height.
    private func warning(for position: ExtraPair.Position) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Close to another pair’s tone in the same ear, so you may hear a throb or a rough sound.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("\(position.name) hint")
            if player.settings.clearSpot(for: position) != nil {
                MoveButton(pairName: position.name) { moveToClearSpot(position) }
            }
        }
        .closeToRowAbove()
        .listRowSeparator(.hidden)
    }

    // MARK: - Settings

    // Each change is one assignment, so the player reacts once.

    private func isOn(_ position: ExtraPair.Position) -> Binding<Bool> {
        Binding {
            player.settings[position].isOn
        } set: { isOn in
            withAnimation(reduceMotion ? nil : .default) {
                player.settings.switchPair(position, on: isOn)
            }
        }
    }

    private func moveToClearSpot(_ position: ExtraPair.Position) {
        let spot = withAnimation(reduceMotion ? nil : .default) {
            player.settings.moveToClearSpot(position)
        }
        // Nil if a second tap comes while the button is still fading out.
        if let spot { announce("\(position.name) moved to \(spot.spokenText)") }
    }

    private func frequency(
        _ ear: WritableKeyPath<TonePair, Double>, of position: ExtraPair.Position, now tones: TonePair
    ) -> Binding<Double> {
        Binding {
            (player.settings[position].tones ?? tones)[keyPath: ear]
        } set: { newValue in
            // Ignores a slider that's still settling after the pair was switched off.
            guard var tones = player.settings[position].playing else { return }
            tones[keyPath: ear] = newValue
            player.settings[position] = ExtraPair(tones, isOn: true)
        }
    }
}

/// A pair's name, with its beat at the other end while it's on.
private struct PairTitle: View {
    let name: String
    let tones: TonePair?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        // Side by side at ordinary text sizes, and stacked at large ones.
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading))
            : AnyLayout(HStackLayout(spacing: 12))
        layout {
            Text(name)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let tones {
                Text(Beats([tones]).shortText)
                    .foregroundStyle(.beat)
                    .monospacedDigit()
            }
        }
    }
}

private extension View {
    /// Puts a list row's content where it would be if it shared the row above,
    /// 12 points below what's there.
    @ViewBuilder func closeToRowAbove() -> some View {
        if #available(iOS 26, *) {
            // The list leaves 15 points above and below each row's content. It
            // would center anything shorter than this in a taller row.
            frame(minHeight: 40, alignment: .top).padding(.top, -18)
        } else {
            // It leaves 11 points here.
            padding(.top, -10)
        }
    }
}

/// Moves a pair away from the tones it's too close to.
private struct MoveButton: View {
    let pairName: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text("Move to a clear spot").multilineTextAlignment(.leading)
        }
        // Like the borderless style above, this one only responds to its own taps.
        .buttonStyle(.bordered)
        .controlSize(.small)
        // The accent color is too dim here. See `sheetToolbarTint`.
        .tint(.white)
        // A small button is hard to hit, so the space around it responds too.
        .frame(minHeight: FavoritesButton.minimumSize)
        .contentShape(.rect)
        .onTapGesture(perform: action)
        // Takes all the height it needs when the text wraps.
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Move \(pairName.lowercased()) to a clear spot")
        .accessibilityIdentifier("\(pairName) move")
    }
}

#Preview {
    LayersSheet(player: Player())
}
