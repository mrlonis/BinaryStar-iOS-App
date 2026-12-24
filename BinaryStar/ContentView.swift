//
//  ContentView.swift
//  BinaryStar
//
//  Created by Matthew Lonis on 12/22/26.
//

import SwiftUI

struct ContentView: View {
    @Bindable var player: Player

    static let margin = 24.0

    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        GeometryReader { screen in
            ScrollView {
                // Only the waves give way when space is tight. Everything else
                // keeps its natural height, so that text is never cut short.
                VStack(spacing: 12) {
                    BeatReadout(beat: player.beat)
                        .fixedSize(horizontal: false, vertical: true)

                    WaveDisplay(
                        traces: WaveTraces(left: player.liveTones.left, right: player.liveTones.right),
                        isPlaying: player.isPlaying
                    )
                    .padding(.horizontal, -Self.margin)

                    controls
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, Self.margin)
                .padding(.vertical, 8)
                .frame(minHeight: screen.size.height, alignment: .top)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        // Stays in reach at every text size while the rest scrolls.
        .safeAreaInset(edge: .bottom, spacing: 0) {
            PlayButton(isPlaying: player.isPlaying, action: player.togglePlayback)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity)
                .background(.black)
        }
        // Typing happens in an alert, so the waves needn't shrink for the keyboard.
        .ignoresSafeArea(.keyboard)
        .background(.black)
        .preferredColorScheme(.dark)
        // Catches anything that changed while the app was suspended.
        .onChange(of: scenePhase) { if scenePhase == .active { player.refreshHints() } }
    }

    private var controls: some View {
        VStack(spacing: 12) {
            FrequencySelector(title: "Left ear", color: .leftEar, frequency: $player.settings.leftFrequency)
            FrequencySelector(title: "Right ear", color: .rightEar, frequency: $player.settings.rightFrequency)
            NoiseSlider(level: $player.settings.noiseLevel)
            TimerControl(
                player: player,
                minutes: $player.settings.timerMinutes,
                ending: $player.settings.ending
            )

            if let message = player.errorMessage {
                note(message, symbol: "exclamationmark.triangle")
            }
            ForEach(player.hints, id: \.self) { hint in
                note(hint.message, symbol: hint == .monoAudio ? "ear" : "headphones")
            }
        }
    }

    private func note(_ text: String, symbol: String) -> some View {
        Label(text, systemImage: symbol)
            .font(.footnote)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

#Preview {
    ContentView(player: Player())
}
