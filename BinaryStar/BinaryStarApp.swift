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

    var body: some Scene {
        WindowGroup {
            ContentView(player: player)
        }
    }
}
