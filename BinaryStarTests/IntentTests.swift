//
//  IntentTests.swift
//  BinaryStarTests
//

import AppIntents
import Foundation
import Testing
@testable import BinaryStar

/// What Siri and Shortcuts can choose from. `PlayerTests` covers what the actions do.
@MainActor
struct FavoriteQueryTests {
    private let favorites: Favorites
    private let query = FavoriteQuery()
    private let evening: Favorite
    private let suggested: Favorite
    private let layered: Favorite

    init() throws {
        favorites = Favorites(defaults: try #require(UserDefaults(suiteName: "IntentTests-\(UUID().uuidString)")))
        query.favorites = favorites
        let sixHertz = Sound(left: 200, right: 206, noiseLevel: 0.2, noiseType: .pink)
        evening = favorites.add(sixHertz, name: "Evening")
        suggested = favorites.add(sixHertz, name: "")
        layered = favorites.add(
            Sound(left: 100, right: 104, toneVolume: 0.6, noiseLevel: 0, noiseType: .pink,
                  extraPairs: [TonePair(left: 300, right: 310)]),
            name: "Café"
        )
    }

    private func names(matching text: String) async throws -> [String] {
        try await query.entities(matching: text).map(\.name)
    }

    @Test func theyAreListedInThePersonsOrder() async throws {
        #expect(try await query.suggestedEntities().map(\.name) == ["Evening", "6 Hz beat", "Café"])
        favorites.move(from: [2], to: 0)
        let entities = try await query.suggestedEntities()
        #expect(entities.map(\.id) == [layered.id, evening.id, suggested.id])
        #expect(entities.map(\.sound) == [layered.sound, evening.sound, suggested.sound])
    }

    @Test func theyAreFoundByIDEvenAfterARename() async throws {
        favorites.rename(evening.id, to: "Night")
        let found = try await query.entities(for: [evening.id])
        #expect(found.map(\.id) == [evening.id] && found.map(\.name) == ["Night"])
        #expect(try await names(matching: "evening").isEmpty)
        #expect(try await names(matching: "night") == ["Night"])
    }

    @Test func aDeletedOneIsNotFound() async throws {
        favorites.delete(evening.id)
        #expect(try await query.entities(for: [evening.id]).isEmpty)
        #expect(try await query.entities(for: [evening.id, layered.id]).map(\.id) == [layered.id])
        #expect(try await names(matching: "Evening").isEmpty)
    }

    @Test func theyAreFoundByName() async throws {
        #expect(try await names(matching: "EVENING") == ["Evening"])
        #expect(try await names(matching: "cafe") == ["Café"])
        #expect(try await names(matching: "6 Hz") == ["6 Hz beat"])
        #expect(try await names(matching: "6 hertz beat") == ["6 Hz beat"])
        #expect(try await names(matching: "Morning").isEmpty)
    }

    @Test func theyShowTheBeatAndTheLevels() {
        func texts(_ favorite: Favorite) -> [String] {
            let shown = FavoriteEntity(favorite).displayRepresentation
            return ([shown.title, shown.subtitle].compactMap(\.self) + shown.synonyms).map { String(localized: $0) }
        }
        #expect(texts(evening) == ["Evening", "6 Hz · Pink 20%"])
        #expect(texts(suggested) == ["6 Hz beat", "6 Hz · Pink 20%", "6 hertz beat"])
        #expect(texts(layered) == ["Café", "4 + 10 Hz · Tones 60% · Noise 0%"])
    }
}

@MainActor
struct LengthQueryTests {
    private let player: Player
    private let query = LengthQuery()

    init() throws {
        player = Player(defaults: try #require(UserDefaults(suiteName: "IntentTests-\(UUID().uuidString)")), health: nil)
        query.player = player
    }

    @Test func theTimerSheetsLengthsAreSuggested() async throws {
        #expect(try await query.suggestedEntities().map(\.id) == [10, 20, 30, 45, 60])
        player.settings.timerMinutes = 25
        #expect(try await query.suggestedEntities().map(\.id) == [10, 20, 25, 30, 45, 60])
        player.settings.timerMinutes = 0
        #expect(try await query.suggestedEntities().map(\.id) == [10, 20, 25, 30, 45, 60])
    }

    @Test(arguments: [
        ("25", 25), ("25 minutes", 25), ("25 min", 25), ("25min", 25), (" 25 Minutes ", 25), ("5", 5), ("480", 480),
    ])
    func aWholeNumberOfMinutesIsFound(text: String, minutes: Int) async throws {
        #expect(try await query.entities(matching: text).map(\.id) == [minutes])
    }

    @Test(arguments: ["2", "4", "481", "2.5", "25.5", "-25", "0", "99999999999999999999", "minutes", "Evening", "25 beats", ""])
    func anythingElseIsNot(text: String) async throws {
        #expect(try await query.entities(matching: text).isEmpty)
    }

    /// A shortcut may use a length that isn't suggested.
    @Test func theyAreFoundByID() async throws {
        #expect(try await query.entities(for: [25, 4, 480, 481, 0]).map(\.id) == [25, 480])
    }

    @Test func theyAreShownAndSaidInMinutes() throws {
        func texts(_ minutes: Int) throws -> [String] {
            let shown = try #require(LengthEntity(minutes: minutes)).displayRepresentation
            return ([shown.title] + shown.synonyms).map { String(localized: $0) }
        }
        #expect(try texts(20) == ["20 minutes", "20 minute", "20 min"])
        #expect(try texts(60) == ["60 minutes", "60 minute", "60 min", "1 hour", "an hour"])
    }
}
