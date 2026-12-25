//
//  LayeredFavoriteTests.swift
//  BinaryStarTests
//

import Foundation
import Testing
@testable import BinaryStar

private let second = TonePair(left: 300, right: 306)
private let third = TonePair(left: 500, right: 506)

private func sound(
    _ extraPairs: TonePair..., noise: Double = 0.2, type: NoiseType = .pink
) -> Sound {
    Sound(left: 200, right: 206, noiseLevel: noise, noiseType: type, extraPairs: extraPairs)
}

@MainActor
struct LayeredFavoriteTests {
    private let defaults: UserDefaults

    init() throws {
        defaults = try #require(UserDefaults(suiteName: "LayeredFavoriteTests-\(UUID().uuidString)"))
    }

    private var relaunched: Favorites { Favorites(defaults: defaults) }

    private func storedSounds() throws -> [[String: Any]] {
        let data = try #require(defaults.data(forKey: "favorites"))
        let entries = try #require(try JSONSerialization.jsonObject(with: data) as? [[String: Any]])
        return try entries.map { try #require($0["sound"] as? [String: Any]) }
    }

    // MARK: - Storage

    /// Exactly what the app stored before favorites had extra pairs, and before
    /// they had a noise type.
    private static let olderFavorites = """
    [{"id":"5E2B7E0C-6C38-4F0B-9C0A-0D6A3C1B7F11","name":"Shore",\
    "sound":{"left":200,"right":206,"noiseLevel":0.5,"noiseType":3}},\
    {"id":"A1F0C3D2-1B7E-4E59-8D53-7C2F9B60E422","name":"Reading",\
    "sound":{"left":100,"right":104,"noiseLevel":0,"noiseType":0}},\
    {"id":"0C9D4B1A-93E6-4B0E-A2B7-F5D8C7E61933","name":"Oldest","sound":{"left":432.5,"right":428.1,"noiseLevel":0.6}}]
    """

    @Test func olderFavoritesAreUnchanged() throws {
        defaults.set(Data(Self.olderFavorites.utf8), forKey: "favorites")
        let favorites = relaunched
        #expect(favorites.all.map(\.name) == ["Shore", "Reading", "Oldest"])
        #expect(favorites.all.map(\.id.uuidString) == [
            "5E2B7E0C-6C38-4F0B-9C0A-0D6A3C1B7F11", "A1F0C3D2-1B7E-4E59-8D53-7C2F9B60E422",
            "0C9D4B1A-93E6-4B0E-A2B7-F5D8C7E61933",
        ])
        #expect(favorites.all.map(\.sound) == [
            sound(noise: 0.5, type: .oceanSwells), Sound(left: 100, right: 104, noiseLevel: 0, noiseType: .pink),
            Sound(left: 432.5, right: 428.1, noiseLevel: 0.6, noiseType: .pink),
        ])
        #expect(favorites.all.allSatisfy { $0.sound.extraPairs.isEmpty })

        // They match the settings that the older version stored, which have no extra pairs either.
        defaults.set(200.0, forKey: "leftFrequency")
        defaults.set(206.0, forKey: "rightFrequency")
        defaults.set(0.5, forKey: "noiseLevel")
        defaults.set(3, forKey: "noiseType")
        #expect(favorites.match(for: Settings(from: defaults).sound)?.name == "Shore")

        // Storing them again adds nothing, even beside a favorite that has extra pairs.
        favorites.add(sound(second), name: "Layered")
        #expect(relaunched.all == favorites.all)
        let stored = try storedSounds()
        for sound in stored.prefix(3) {
            #expect(Set(sound.keys) == ["left", "right", "noiseLevel", "noiseType"])
        }
        #expect(stored[0] as NSDictionary == ["left": 200, "right": 206, "noiseLevel": 0.5, "noiseType": 3])
        #expect(stored[3]["extraPairs"] as? NSArray == [["left": 300, "right": 306]])
    }

    @Test func extraPairsSurviveARelaunchInOrder() {
        let favorites = Favorites(defaults: defaults)
        for sound in [sound(), sound(second), sound(third, second), sound(second, second)] {
            favorites.add(sound, name: "Saved")
        }
        #expect(relaunched.all == favorites.all)
        #expect(relaunched.all.map(\.sound.extraPairs) == [[], [second], [third, second], [second, second]])
    }

    @Test func aBadExtraPairLosesOnlyItsOwnFavorite() throws {
        func entry(_ name: String, _ extraPairs: Any) -> [String: Any] {
            ["id": UUID().uuidString, "name": name,
             "sound": ["left": 200, "right": 206, "noiseLevel": 0.2, "noiseType": 0, "extraPairs": extraPairs]]
        }
        let good = ["left": 300, "right": 306]
        let bad: [Any] = [["left": 300], ["left": 300, "right": "306"], "300", 300, NSNull(), [good], [String: Any]()]
        let stored = [entry("First", [good])] + bad.map { entry("Bad", [good, $0]) } + [
            entry("Bad", "none"), entry("Bad", good), entry("Empty", [Any]()),
            entry("Too many", [good, ["left": 500, "right": 506], ["left": 700, "right": 706]]),
            entry("Corrected", [["left": 5, "right": 9_999], ["left": 300.04, "right": 306]]),
        ]
        defaults.set(try JSONSerialization.data(withJSONObject: stored), forKey: "favorites")
        #expect(relaunched.all.map(\.name) == ["First", "Empty", "Too many", "Corrected"])
        #expect(relaunched.all.map(\.sound.extraPairs) == [
            [second], [], [second, third], [TonePair(left: 40, right: 1_000), TonePair(left: 300, right: 306)],
        ])
    }

    // MARK: - Matching and using

    @Test func onlyTheSameExtraPairsMatchInAnyOrder() {
        let favorites = Favorites(defaults: defaults)
        let favorite = favorites.add(sound(second, third), name: "Saved")
        #expect(favorites.match(for: sound(second, third)) == favorite)
        #expect(favorites.match(for: sound(third, second)) == favorite)
        for other in [sound(), sound(second), sound(third), sound(second, second), sound(third, third),
                      sound(second, TonePair(left: 500, right: 505.9)), sound(second, TonePair(left: 506, right: 500))] {
            #expect(favorites.match(for: other) == nil, "\(other.text)")
        }
        #expect(sound(second) != sound(second, second) && sound(second, second) != sound(second, third))
    }

    @Test func aPairThatIsOffPlaysNoPart() {
        var settings = Settings()
        settings.secondPair = ExtraPair(second, isOn: false)
        settings.thirdPair = ExtraPair(third, isOn: true)
        #expect(settings.sound == sound(third))
        settings.secondPair = ExtraPair(TonePair(left: 700, right: 710), isOn: false)
        #expect(settings.sound == sound(third))
        settings.switchPair(.third, on: false)
        #expect(settings.sound == sound())
    }

    @Test func usingAFavoriteFillsThePairsInOrderAndKeepsTheRest() {
        let remembered = (TonePair(left: 700, right: 710), TonePair(left: 800, right: 820))
        for isOn in [false, true] {
            var before = Settings()
            before.secondPair = ExtraPair(remembered.0, isOn: isOn)
            before.thirdPair = ExtraPair(remembered.1, isOn: isOn)

            var settings = before
            settings.sound = sound()
            #expect(settings.secondPair == ExtraPair(remembered.0, isOn: false))
            #expect(settings.thirdPair == ExtraPair(remembered.1, isOn: false))
            #expect(settings.sound == sound())

            settings = before
            settings.sound = sound(second)
            #expect(settings.secondPair == ExtraPair(second, isOn: true))
            #expect(settings.thirdPair == ExtraPair(remembered.1, isOn: false))
            #expect(settings.sound == sound(second))

            settings = before
            settings.sound = sound(third, second)
            #expect(settings.secondPair == ExtraPair(third, isOn: true) && settings.thirdPair == ExtraPair(second, isOn: true))
            #expect(settings.sound == sound(second, third))
        }
        var settings = Settings()
        settings.sound = sound(second, noise: 0)
        #expect(settings.thirdPair == ExtraPair(), "One that was never on stays never set")
    }

    // MARK: - Wording

    /// Word for word what the app said before there were extra pairs.
    @Test(arguments: [
        (0.2, NoiseType.white, "White 20%", "white noise 20 percent"),
        (0.2, .pink, "Pink 20%", "pink noise 20 percent"),
        (0.35, .brown, "Brown 35%", "brown noise 35 percent"),
        (0.5, .oceanSwells, "Ocean swells 50%", "ocean swells 50 percent"),
        (1, .oceanSurf, "Ocean surf 100%", "ocean surf 100 percent"),
        (0, .oceanSurf, "Noise 0%", "noise 0 percent"),
    ])
    func onePairReadsAsItAlwaysDid(level: Double, type: NoiseType, text: String, spoken: String) {
        let sound = sound(noise: level, type: type)
        #expect(sound.text == "Left 200 · Right 206 · \(text)")
        #expect(sound.spokenText == "left 200 hertz, right 206 hertz, \(spoken)")
        #expect(sound.beatText == "6 Hz" && sound.spokenBeatText == "6 hertz beat")
    }

    @Test func eachPairAndTheNoiseGetTheirOwnLines() {
        let two = sound(TonePair(left: 300, right: 310), noise: 0.5, type: .oceanSwells)
        #expect(two.text == "Left 200 · Right 206\nLeft 300 · Right 310\nOcean swells 50%")
        #expect(two.spokenText == "left 200 hertz, right 206 hertz, second pair left 300 hertz, right 310 hertz, ocean swells 50 percent")
        #expect(two.beatText == "6 + 10 Hz" && two.spokenBeatText == "6 hertz and 10 hertz beats")

        let three = sound(TonePair(left: 300, right: 310), TonePair(left: 500, right: 503), noise: 0)
        #expect(three.text == "Left 200 · Right 206\nLeft 300 · Right 310\nLeft 500 · Right 503\nNoise 0%")
        #expect(three.spokenText == """
        left 200 hertz, right 206 hertz, second pair left 300 hertz, right 310 hertz, \
        third pair left 500 hertz, right 503 hertz, noise 0 percent
        """)
        #expect(three.beatText == "6 + 10 + 3 Hz")
    }

    @Test func suggestedNamesFollowTheBigText() {
        func name(_ sound: Sound) -> String { Favorite.suggestedName(for: sound, avoiding: []) }
        #expect(name(sound()) == "6 Hz beat")
        #expect(name(sound(second)) == "6 Hz beat", "The same beat twice")
        #expect(name(sound(TonePair(left: 300, right: 310))) == "6 + 10 Hz beats")
        #expect(name(sound(TonePair(left: 300, right: 310), TonePair(left: 500, right: 503))) == "6 + 10 + 3 Hz")
        let favorites = Favorites(defaults: defaults)
        favorites.add(sound(TonePair(left: 300, right: 310)), name: "")
        #expect(favorites.suggestedName(for: sound(TonePair(left: 500, right: 510))) == "6 + 10 Hz beats 2")
    }
}
