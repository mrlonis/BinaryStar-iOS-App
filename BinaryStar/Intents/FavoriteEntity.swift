//
//  FavoriteEntity.swift
//  BinaryStar
//

import AppIntents

/// A favorite, as Siri and Shortcuts see it.
nonisolated struct FavoriteEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Favorite"
    static let defaultQuery = FavoriteQuery()

    /// The favorite's own, so that a shortcut survives a rename.
    let id: UUID
    let name: String
    let sound: Sound

    init(_ favorite: Favorite) {
        id = favorite.id
        name = favorite.name
        sound = favorite.sound
    }

    /// Such as "6 Hz · Pink 20%".
    var details: String { "\(sound.beatText) · \(sound.levelText)" }

    /// The name the way it's said, if that's different.
    var spokenName: String? {
        name.contains("Hz") ? name.replacingOccurrences(of: "Hz", with: "hertz") : nil
    }

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(
            title: "\(name)",
            subtitle: "\(details)",
            synonyms: spokenName.map { ["\($0)"] } ?? []
        )
    }
}

/// A favorite that has been deleted just isn't found.
struct FavoriteQuery: EntityStringQuery {
    @Dependency var favorites: Favorites

    @MainActor func entities(for identifiers: [UUID]) async throws -> [FavoriteEntity] {
        favorites.all.filter { identifiers.contains($0.id) }.map(FavoriteEntity.init)
    }

    @MainActor func entities(matching string: String) async throws -> [FavoriteEntity] {
        try await suggestedEntities().filter { favorite in
            [favorite.name, favorite.spokenName].contains { $0?.localizedStandardContains(string) == true }
        }
    }

    @MainActor func suggestedEntities() async throws -> [FavoriteEntity] {
        favorites.all.map(FavoriteEntity.init)
    }
}
