//
//  FavoritesButton.swift
//  BinaryStar
//

import SwiftUI

/// A star that opens the favorites, filled in when the current sound is one of them.
struct FavoritesButton: View {
    static let minimumSize = 44.0

    /// The name of the favorite that matches the current sound.
    let savedName: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: savedName == nil ? "star" : "star.fill")
                .font(.title2)
                .frame(minWidth: Self.minimumSize, minHeight: Self.minimumSize)
                .contentShape(.rect)
        }
        .accessibilityLabel("Favorites")
        .accessibilityValue(savedName.map { "This sound is saved as \($0)" } ?? "This sound isn’t saved")
        .accessibilityIdentifier("favoritesButton")
    }
}
