//
//  PlayButton.swift
//  BinaryStar
//

import SwiftUI

struct PlayButton: View {
    let isPlaying: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                .font(.system(size: 30))
                .foregroundStyle(.white)
                .frame(width: 72, height: 72)
                .background(.tint, in: .circle)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isPlaying ? "Pause" : "Play")
        .accessibilityIdentifier("playButton")
    }
}
