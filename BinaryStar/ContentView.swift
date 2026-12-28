//
//  ContentView.swift
//  BinaryStar
//
//  Created by Matthew Lonis on 12/22/26.
//

import SwiftUI

struct ContentView: View {
    @Bindable var player: Player
    let favorites: Favorites
    let ageCheck: AgeCheck

    static let margin = 24.0
    /// How far the buttons beside the beat, and the one beside Play, are from the edges of the screen.
    private static let buttonMargin = 8.0
    private static let verticalPadding = 8.0

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// Whether the rows need more height than the full-size Play button leaves them.
    @State private var isTight = false
    /// Not private, so that tests can begin with a sheet open.
    @State var openSheet: Sheet?
    /// True until a sheet has finished closing. An alert shown before that gets lost.
    @State private var isBehindSheet = false

    enum Sheet: Identifiable, CaseIterable {
        case favorites, layers, timer, settings
        var id: Self { self }
    }

    /// Whether iOS can show a sheet of its own without hiding or losing one of the app's.
    private var isInFront: Bool {
        scenePhase == .active && openSheet == nil && !isBehindSheet && !player.isShowingAudioAlert
    }

    /// Anyone who chose larger text should get it, so those sizes scroll instead.
    private var canCompact: Bool { dynamicTypeSize <= .large }
    private var isCompact: Bool { isTight && canCompact }

    var body: some View {
        GeometryReader { screen in
            let controls = WindowControls(over: screen)
            // Always measured with the full-size Play button. Otherwise shrinking
            // the button would make room for it to grow back.
            let height = screen.size.height - controls.top - controls.bottom
                - PlayButton.regularSize - 4 * Self.verticalPadding
            ScrollView {
                rows(filling: height)
                    .onGeometryChange(for: Bool.self) { $0.size.height > height + 0.5 } action: { isTight = $0 }
                    .padding(.horizontal, Self.margin)
                    .padding(.vertical, Self.verticalPadding)
            }
            .scrollBounceBehavior(.basedOnSize)
            .safeAreaPadding(.top, controls.top)
            // Stays in reach at every text size while the rest scrolls.
            .safeAreaInset(edge: .bottom, spacing: 0) {
                PlayButton(
                    isPlaying: player.isPlaying,
                    size: isCompact ? PlayButton.compactSize : PlayButton.regularSize,
                    action: player.togglePlayback
                )
                .frame(maxWidth: .infinity)
                // Beside the Play button, below the star. As an overlay, it can't
                // move the button or make the bar taller.
                .overlay(alignment: .trailing) {
                    SettingsButton { openSheet = .settings }
                        .padding(.trailing, controls.trailing + Self.buttonMargin)
                }
                .padding(.vertical, Self.verticalPadding)
                .padding(.bottom, controls.bottom)
                .background(.black)
            }
        }
        // Typing happens in an alert, so the waves needn't shrink for the keyboard.
        .ignoresSafeArea(.keyboard)
        .background(.black)
        .preferredColorScheme(.dark)
        .audioAlert(for: player, isInFront: !isBehindSheet && !ageCheck.isAsking)
        .onChange(of: openSheet, initial: true) {
            if openSheet != nil { isBehindSheet = true }
        }
        .sheet(item: $openSheet) {
            isBehindSheet = openSheet != nil
        } content: { sheet in
            Group {
                switch sheet {
                case .favorites: FavoritesList(player: player, favorites: favorites)
                case .layers: LayersSheet(player: player)
                case .timer: TimerSheet(player: player)
                case .settings: SettingsSheet(player: player)
                }
            }
            .audioAlert(for: player, isInFront: openSheet != nil && !ageCheck.isAsking)
        }
        .ageCheck(ageCheck, canAsk: isInFront)
        // Catches anything that changed while the app was suspended.
        .onChange(of: scenePhase) {
            guard scenePhase == .active else { return }
            player.refreshHints()
            player.refreshHealthPermission()
        }
    }

    /// The waves grow into spare height. When even the smallest waves don't
    /// fit, the spacing, the beat text, and the Play button shrink a little, and
    /// the waves lose their labels if that still isn't enough.
    private func rows(filling height: CGFloat) -> some View {
        GrowingStack(
            spacing: 12,
            height: height,
            compact: canCompact
                ? .init(spacing: 8, extraHeight: PlayButton.regularSize - PlayButton.compactSize)
                : nil
        ) {
            beatRow

            WaveDisplay(
                traces: WaveTraces(left: player.liveTones.left, right: player.liveTones.right),
                isPlaying: player.isPlaying
            )
            .padding(.horizontal, -Self.margin)

            Group {
                FrequencySelector(title: "Left ear", color: .leftEar, frequency: $player.settings.leftFrequency)
                FrequencySelector(title: "Right ear", color: .rightEar, frequency: $player.settings.rightFrequency)
                ToneSlider(volume: $player.settings.toneVolume)
                NoiseSlider(
                    type: $player.settings.noiseType,
                    level: $player.settings.noiseLevel,
                    isCompact: isCompact
                )
                TimerControl(player: player) { openSheet = .timer }

                ForEach(player.hints, id: \.self) { hint in
                    note(hint.message, symbol: hint == .monoAudio ? "ear" : "headphones")
                }
            }
            // Keeps text from being cut short when space is tight.
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// The buttons float beside the number, so that they add no height. At the
    /// largest text sizes there's no room beside it, so they go above.
    @ViewBuilder private var beatRow: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(spacing: 0) {
                HStack {
                    layers
                    Spacer()
                    star
                }
                BeatReadout(beats: player.beats)
            }
        } else {
            BeatReadout(
                beats: player.beats,
                numberInset: Self.buttonMargin + TapTarget.minimumSize - Self.margin
            )
            .overlay(alignment: Alignment(horizontal: .leading, vertical: .beatNumber)) { layers }
            .overlay(alignment: Alignment(horizontal: .trailing, vertical: .beatNumber)) { star }
        }
    }

    private var layers: some View {
        // The settings, as in the sheet, which shows the same warnings.
        LayersButton(
            count: player.settings.extraTones.count,
            hasCloseTones: player.settings.hasAnyCloseTones
        ) {
            openSheet = .layers
        }
        .padding(.leading, Self.buttonMargin - Self.margin)
    }

    private var star: some View {
        // The settings, not the live tones, which drift during an ease-in and a
        // Wake ending.
        FavoritesButton(savedName: favorites.match(for: player.settings.sound)?.name) {
            openSheet = .favorites
        }
        .padding(.trailing, Self.buttonMargin - Self.margin)
    }

    private func note(_ text: String, symbol: String) -> some View {
        Label(text, systemImage: symbol)
            .font(.footnote)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

#Preview {
    ContentView(player: Player(), favorites: Favorites(), ageCheck: AgeCheck())
}
