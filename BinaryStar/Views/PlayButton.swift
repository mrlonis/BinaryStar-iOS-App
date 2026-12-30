//
//  PlayButton.swift
//  BinaryStar
//

import SwiftUI

struct PlayButton: View {
    nonisolated static let largeSize = 84.0
    nonisolated static let regularSize = 72.0
    nonisolated static let compactSize = 60.0

    let isPlaying: Bool
    let size: Double
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                .font(.system(size: size * 5 / 12))
                .foregroundStyle(.white)
                .frame(width: size, height: size)
                .background(.tint, in: .circle)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isPlaying ? "Pause" : "Play")
        .accessibilityIdentifier("playButton")
    }
}
