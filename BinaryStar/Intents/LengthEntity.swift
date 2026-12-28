//
//  LengthEntity.swift
//  BinaryStar
//

import AppIntents

/// How long a session lasts. A plain number couldn't be part of a phrase for Siri.
nonisolated struct LengthEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Length"
    static let defaultQuery = LengthQuery()

    /// In minutes.
    let id: Int

    /// Nil if a session can't be this long.
    init?(minutes: Int) {
        guard Settings.timerRange.contains(minutes) else { return nil }
        id = minutes
    }

    /// Reads a number, with or without the unit. Unlike the Timer sheet, this
    /// doesn't use the nearest limit, because typing "25" begins with "2".
    init?(_ text: String) {
        var text = text.trimmingCharacters(in: .whitespaces).lowercased()
        if let unit = ["minutes", "minute", "min"].first(where: text.hasSuffix) {
            text = text.dropLast(unit.count).trimmingCharacters(in: .whitespaces)
        }
        guard let minutes = Int(text) else { return nil }
        self.init(minutes: minutes)
    }

    var name: String { "\(id) minutes" }

    var synonyms: [String] {
        ["\(id) minute", "\(id) min"] + (id == 60 ? ["1 hour", "an hour"] : [])
    }

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)", synonyms: synonyms.map { "\($0)" })
    }
}

struct LengthQuery: EntityStringQuery {
    @Dependency var player: Player

    func entities(for identifiers: [Int]) async throws -> [LengthEntity] {
        identifiers.compactMap(LengthEntity.init(minutes:))
    }

    func entities(matching string: String) async throws -> [LengthEntity] {
        LengthEntity(string).map { [$0] } ?? []
    }

    /// The lengths in the Timer sheet, without Off, which isn't a length.
    @MainActor func suggestedEntities() async throws -> [LengthEntity] {
        player.settings.timerChoices.compactMap(LengthEntity.init(minutes:))
    }
}
