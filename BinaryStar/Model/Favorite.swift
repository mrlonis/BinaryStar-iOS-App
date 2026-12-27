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
    /// 0.1 to 1, in whole percents.
    let toneVolume: Double
    /// 0 to 1, in whole percents.
    let noiseLevel: Double
    /// Always pink at 0%, where the type can't be heard and so makes no difference.
    let noiseType: NoiseType

    init(
        left: Double, right: Double, toneVolume: Double = 1, noiseLevel: Double, noiseType: NoiseType,
        extraPairs: [TonePair] = []
    ) {
        self.left = Frequency.allowed(left)
        self.right = Frequency.allowed(right)
        self.extraPairs = extraPairs.prefix(ExtraPair.Position.allCases.count).map(\.allowed)
        self.toneVolume = Self.wholePercents(Settings.allowedToneVolume(toneVolume))
        self.noiseLevel = Self.wholePercents(min(max(noiseLevel, 0), 1))
        self.noiseType = self.noiseLevel > 0 ? noiseType : .pink
    }

    private static func wholePercents(_ value: Double) -> Double {
        (value * 100).rounded() / 100
    }

    /// Every pair, starting with the one on the main screen.
    var pairs: [TonePair] { [TonePair(left: left, right: right)] + extraPairs }

    // MARK: - Text

    private var isFullVolume: Bool { toneVolume == 1 }

    /// Such as "Tones 60% · Ocean surf 20%". The tones are left out at full
    /// volume, which leaves "Ocean surf 20%", or "Noise 0%".
    var levelText: String {
        func percent(_ value: Double) -> String { value.formatted(.percent.precision(.fractionLength(0))) }
        let noise = "\(noiseLevel > 0 ? noiseType.shortName : "Noise") \(percent(noiseLevel))"
        return isFullVolume ? noise : "Tones \(percent(toneVolume)) · \(noise)"
    }
    /// Such as "Left 200 · Right 206 · Tones 60% · Pink 20%". With extra pairs,
    /// each pair gets its own line, and the levels share the last one.
    var text: String {
        (pairs.map(\.text) + [levelText]).joined(separator: extraPairs.isEmpty ? " · " : "\n")
    }

    /// Such as "6 Hz".
    var beatText: String { beats.shortText }

    /// For VoiceOver.
    var spokenText: String {
        let names = [""] + ExtraPair.Position.allCases.map { "\($0.name.lowercased()) " }
        let tones = zip(names, pairs).map { "\($0)\($1.spokenText)" }
        func percent(_ value: Double) -> String { "\(Int((value * 100).rounded())) percent" }
        let volume = isFullVolume ? [] : ["tones \(percent(toneVolume))"]
        let noise = "\(noiseLevel > 0 ? noiseType.name.lowercased() : "noise") \(percent(noiseLevel))"
        return (tones + volume + [noise]).joined(separator: ", ")
    }

    var spokenBeatText: String { beats.spokenText }

    fileprivate var beats: Beats { Beats(pairs) }
}

nonisolated extension Sound: Equatable {
    /// The extra pairs may be in either order, because every pair is equally loud.
    static func == (sound: Sound, other: Sound) -> Bool {
        sound.left == other.left && sound.right == other.right
            && sound.toneVolume == other.toneVolume
            && sound.noiseLevel == other.noiseLevel && sound.noiseType == other.noiseType
            // There are at most two, so the only other order is the reverse.
            && (sound.extraPairs == other.extraPairs || sound.extraPairs == other.extraPairs.reversed())
    }
}

nonisolated extension Sound: Codable {
    /// Every value is required. Going through the usual initializer corrects any
    /// that are out of range.
    init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            left: try values.decode(Double.self, forKey: .left),
            right: try values.decode(Double.self, forKey: .right),
            toneVolume: try values.decode(Double.self, forKey: .toneVolume),
            noiseLevel: try values.decode(Double.self, forKey: .noiseLevel),
            noiseType: try values.decode(NoiseType.self, forKey: .noiseType),
            extraPairs: try values.decode([TonePair].self, forKey: .extraPairs)
        )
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
                left: leftFrequency, right: rightFrequency, toneVolume: toneVolume, noiseLevel: noiseLevel,
                noiseType: noiseType, extraPairs: extraTones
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
            toneVolume = newValue.toneVolume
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
