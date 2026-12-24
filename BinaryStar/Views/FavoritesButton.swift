//
//  FavoritesButton.swift
//  BinaryStar
//

import SwiftUI

/// A star that opens the favorites, filled in when the current settings are one of them.
struct FavoritesButton: View {
    static let minimumSize = 44.0

    /// The name of the favorite that matches the current settings.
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
        .accessibilityValue(savedName.map { "Current settings saved as \($0)" } ?? "Current settings not saved")
        .accessibilityIdentifier("favoritesButton")
    }
}
