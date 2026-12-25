//
//  Favorite.swift
//  BinaryStar
//

import Foundation

/// The part of the settings that a favorite remembers.
///
/// Values are always in range and rounded to what the screen shows, so two
/// sounds are equal exactly when they look the same.
nonisolated struct Sound: Equatable, Sendable {
    let left: Double
    let right: Double
    /// 0 to 1, in whole percents.
    let noiseLevel: Double
    /// Always pink at 0%, where the type can't be heard and so makes no difference.
    let noiseType: NoiseType

    init(left: Double, right: Double, noiseLevel: Double, noiseType: NoiseType) {
        self.left = Frequency.allowed(left)
        self.right = Frequency.allowed(right)
        self.noiseLevel = (min(max(noiseLevel, 0), 1) * 100).rounded() / 100
        self.noiseType = self.noiseLevel > 0 ? noiseType : .pink
    }

    // MARK: - Text

    var leftText: String { "Left \(Frequency.text(left))" }
    var rightText: String { "Right \(Frequency.text(right))" }
    /// Such as "Ocean surf 20%", or "Noise 0%".
    var noiseText: String {
        let percent = noiseLevel.formatted(.percent.precision(.fractionLength(0)))
        return "\(noiseLevel > 0 ? noiseType.shortName : "Noise") \(percent)"
    }
    /// Such as "Left 200 · Right 206 · Pink 20%".
    var text: String { "\(leftText) · \(rightText) · \(noiseText)" }
    /// Such as "6 Hz".
    var beatText: String { "\(Frequency.text(beat.frequency)) Hz" }

    /// For VoiceOver.
    var spokenText: String {
        """
        left \(Frequency.spokenText(left)), right \(Frequency.spokenText(right)), \
        \(noiseLevel > 0 ? noiseType.name.lowercased() : "noise") \(Int((noiseLevel * 100).rounded())) percent
        """
    }

    var spokenBeatText: String { "\(Frequency.spokenText(beat.frequency)) beat" }

    private var beat: Beat { Beat(left: left, right: right) }
}

nonisolated extension Sound: Codable {
    /// Goes through the usual initializer, so that stored values are corrected too.
    init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            left: try values.decode(Double.self, forKey: .left),
            right: try values.decode(Double.self, forKey: .right),
            noiseLevel: try values.decode(Double.self, forKey: .noiseLevel),
            // Favorites from before there was a choice have no type, and were pink.
            // An unknown type shouldn't lose the rest of the favorite either.
            noiseType: (try? values.decode(NoiseType.self, forKey: .noiseType)) ?? .pink
        )
    }
}

nonisolated extension Settings {
    /// Leaves the timer and its ending alone, and also the noise type at 0%.
    var sound: Sound {
        get { Sound(left: leftFrequency, right: rightFrequency, noiseLevel: noiseLevel, noiseType: noiseType) }
        set {
            leftFrequency = newValue.left
            rightFrequency = newValue.right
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
        let name = "\(sound.beatText) beat"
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
