//
//  ContentView.swift
//  BinaryStar
//
//  Created by Matthew Lonis on 12/22/26.
//

import SwiftUI

/// A bare screen for listening tests. The real interface comes next.
struct ContentView: View {
    let player: Player

    var body: some View {
        VStack(spacing: 40) {
            HStack(spacing: 48) {
                frequency("Left", player.leftFrequency)
                frequency("Right", player.rightFrequency)
            }

            Button(action: player.togglePlayback) {
                Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 44))
                    .frame(width: 120, height: 120)
                    .background(.tint.opacity(0.25), in: .circle)
            }
            .accessibilityLabel(player.isPlaying ? "Pause" : "Play")
            .accessibilityIdentifier("playButton")

            if let message = player.errorMessage {
                Text(message)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.black)
        .tint(.indigo)
    }

    private func frequency(_ ear: String, _ value: Double) -> some View {
        VStack {
            Text(ear).foregroundStyle(.secondary)
            Text("\(value.formatted()) Hz").font(.title2.monospacedDigit())
        }
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    ContentView(player: Player())
}
