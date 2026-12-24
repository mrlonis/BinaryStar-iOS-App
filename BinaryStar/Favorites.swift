//
//  Favorites.swift
//  BinaryStar
//

import Observation
import SwiftUI

/// The saved favorites, in the person's own order. Every change is stored at once.
@Observable
final class Favorites {
    private(set) var all: [Favorite] {
        didSet { if all != oldValue { save() } }
    }

    @ObservationIgnored private let defaults: UserDefaults
    private static let key = "favorites"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        all = Self.load(from: defaults)
    }

    func match(for sound: Sound) -> Favorite? {
        all.first { $0.sound == sound }
    }

    func suggestedName(for sound: Sound) -> String {
        Favorite.suggestedName(for: sound, avoiding: all)
    }

    // MARK: - Changes

    /// Adds to the end. A blank name becomes the suggested one.
    @discardableResult
    func add(_ sound: Sound, name: String) -> Favorite {
        let favorite = Favorite(
            id: UUID(),
            name: Favorite.cleanName(name) ?? suggestedName(for: sound),
            sound: sound
        )
        all.append(favorite)
        return favorite
    }

    /// A blank name changes nothing.
    func rename(_ id: Favorite.ID, to name: String) {
        guard let name = Favorite.cleanName(name),
              let index = all.firstIndex(where: { $0.id == id })
        else { return }
        all[index].name = name
    }

    func delete(_ id: Favorite.ID) {
        all.removeAll { $0.id == id }
    }

    func move(from offsets: IndexSet, to destination: Int) {
        all.move(fromOffsets: offsets, toOffset: destination)
    }

    // MARK: - Storage

    private func save() {
        guard let data = try? JSONEncoder().encode(all) else { return }
        defaults.set(data, forKey: Self.key)
    }

    private static func load(from defaults: UserDefaults) -> [Favorite] {
        guard let data = defaults.data(forKey: key),
              let entries = try? JSONDecoder().decode([Entry].self, from: data)
        else { return [] }
        return entries.compactMap(\.favorite)
    }

    /// Reads as nil instead of failing, so that one bad entry doesn't lose the rest.
    private struct Entry: Decodable {
        let favorite: Favorite?

        init(from decoder: any Decoder) {
            favorite = try? Favorite(from: decoder)
        }
    }
}
