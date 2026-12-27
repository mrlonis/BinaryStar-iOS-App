//
//  Favorite.swift
//  BinaryStar
//

import Foundation

/// The part of the settings that a favorite remembers.
///
/// Values are always in range and rounded to what the screen shows, so sounds
/// that look the same are equal.
nonisolated struct Sound: Sendable {
    let left: Double
    let right: Double
    /// The second and third pairs that are on, in order. Often empty.
    let extraPairs: [TonePair]
    /// 0 to 1, in whole percents.
    let noiseLevel: Double
    /// Always pink at 0%, where the type can't be heard and so makes no difference.
    let noiseType: NoiseType

    init(left: Double, right: Double, noiseLevel: Double, noiseType: NoiseType, extraPairs: [TonePair] = []) {
        self.left = Frequency.allowed(left)
        self.right = Frequency.allowed(right)
        self.extraPairs = extraPairs.prefix(ExtraPair.Position.allCases.count).map(\.allowed)
        self.noiseLevel = (min(max(noiseLevel, 0), 1) * 100).rounded() / 100
        self.noiseType = self.noiseLevel > 0 ? noiseType : .pink
    }

    /// Every pair, starting with the one on the main screen.
    var pairs: [TonePair] { [TonePair(left: left, right: right)] + extraPairs }

    // MARK: - Text

    /// Such as "Ocean surf 20%", or "Noise 0%".
    var noiseText: String {
        let percent = noiseLevel.formatted(.percent.precision(.fractionLength(0)))
        return "\(noiseLevel > 0 ? noiseType.shortName : "Noise") \(percent)"
    }
    /// Such as "Left 200 · Right 206 · Pink 20%". With extra pairs, each pair
    /// gets its own line, and the noise gets the last one.
    var text: String {
        (pairs.map(\.text) + [noiseText]).joined(separator: extraPairs.isEmpty ? " · " : "\n")
    }

    /// Such as "6 Hz".
    var beatText: String { beats.shortText }

    /// For VoiceOver.
    var spokenText: String {
        let names = [""] + ExtraPair.Position.allCases.map { "\($0.name.lowercased()) " }
        let tones = zip(names, pairs).map { "\($0)\($1.spokenText)" }
        let noise = noiseLevel > 0 ? noiseType.name.lowercased() : "noise"
        return (tones + ["\(noise) \(Int((noiseLevel * 100).rounded())) percent"]).joined(separator: ", ")
    }

    var spokenBeatText: String { beats.spokenText }

    fileprivate var beats: Beats { Beats(pairs) }
}

nonisolated extension Sound: Equatable {
    /// The extra pairs may be in either order, because every pair is equally loud.
    static func == (sound: Sound, other: Sound) -> Bool {
        sound.left == other.left && sound.right == other.right
            && sound.noiseLevel == other.noiseLevel && sound.noiseType == other.noiseType
            // There are at most two, so the only other order is the reverse.
            && (sound.extraPairs == other.extraPairs || sound.extraPairs == other.extraPairs.reversed())
    }
}

nonisolated extension Sound: Codable {
    private enum CodingKeys: CodingKey {
        case left, right, noiseLevel, noiseType, extraPairs
    }

    /// Goes through the usual initializer, so that stored values are corrected too.
    init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            left: try values.decode(Double.self, forKey: .left),
            right: try values.decode(Double.self, forKey: .right),
            noiseLevel: try values.decode(Double.self, forKey: .noiseLevel),
            // Favorites from before there was a choice have no type, and were pink.
            // An unknown type shouldn't lose the rest of the favorite either.
            noiseType: (try? values.decode(NoiseType.self, forKey: .noiseType)) ?? .pink,
            // Unlike the noise, a missing pair would leave a different beat, so a
            // favorite with an unreadable one is no use.
            extraPairs: try values.decodeIfPresent([TonePair].self, forKey: .extraPairs) ?? []
        )
    }

    /// Leaves out the extra pairs if there are none, as before they existed.
    func encode(to encoder: any Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(left, forKey: .left)
        try values.encode(right, forKey: .right)
        try values.encode(noiseLevel, forKey: .noiseLevel)
        try values.encode(noiseType, forKey: .noiseType)
        if !extraPairs.isEmpty { try values.encode(extraPairs, forKey: .extraPairs) }
    }
}

nonisolated extension TonePair {
    var leftText: String { "Left \(Frequency.text(left))" }
    var rightText: String { "Right \(Frequency.text(right))" }
    /// Such as "Left 200 · Right 206".
    var text: String { "\(leftText) · \(rightText)" }
    /// For VoiceOver.
    var spokenText: String { "left \(Frequency.spokenText(left)), right \(Frequency.spokenText(right))" }
}

nonisolated extension Settings {
    /// Leaves the timer, its ending, and the ease-in alone, and also the noise type at 0%.
    ///
    /// Extra pairs go into the second and then the third pair. One that isn't
    /// needed is switched off, but keeps its frequencies.
    var sound: Sound {
        get {
            Sound(
                left: leftFrequency, right: rightFrequency, noiseLevel: noiseLevel, noiseType: noiseType,
                extraPairs: extraTones
            )
        }
        set {
            leftFrequency = newValue.left
            rightFrequency = newValue.right
            for (index, position) in ExtraPair.Position.allCases.enumerated() {
                self[position] = index < newValue.extraPairs.count
                    ? ExtraPair(newValue.extraPairs[index], isOn: true)
                    : self[position].switched(on: false)
            }
            noiseLevel = newValue.noiseLevel
            if newValue.noiseLevel > 0 { noiseType = newValue.noiseType }
        }
    }
}

/// A sound saved under a name.
nonisolated struct Favorite: Identifiable, Equatable, Codable, Sendable {
    let id: UUID
    var name: String
    let sound: Sound
}

// MARK: - Names

nonisolated extension Favorite {
    private static let longestName = 40

    /// Trimmed and cut to length. Nil if there's nothing left.
    static func cleanName(_ text: String) -> String? {
        func trimmed(_ text: some StringProtocol) -> String {
            text.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        // Trimmed again in case the cut falls just after a space. A `Character`
        // is a whole emoji, however many code points it takes.
        let name = trimmed(trimmed(text).prefix(longestName))
        return name.isEmpty ? nil : name
    }

    /// The beat, such as "6 Hz beat", with a number added if that name is taken.
    static func suggestedName(for sound: Sound, avoiding favorites: [Favorite]) -> String {
        let name = sound.beats.text
        let taken = Set(favorites.map { $0.name.lowercased() })
        var suggestion = name
        var number = 2
        while taken.contains(suggestion.lowercased()) {
            suggestion = "\(name) \(number)"
            number += 1
        }
        return suggestion
    }
}
