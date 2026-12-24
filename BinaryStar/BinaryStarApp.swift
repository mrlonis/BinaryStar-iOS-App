//
//  BinaryStarApp.swift
//  BinaryStar
//
//  Created by Matthew Lonis on 12/22/26.
//

import SwiftUI

@main
struct BinaryStarApp: App {
    @State private var player = Player()
    @State private var favorites = Favorites()

    var body: some Scene {
        WindowGroup {
            ContentView(player: player, favorites: favorites)
        }
    }
}
