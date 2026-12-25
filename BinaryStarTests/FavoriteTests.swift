//
//  FavoriteTests.swift
//  BinaryStarTests
//

import Foundation
import Testing
@testable import BinaryStar

private let evening = Sound(left: 200, right: 206, noiseLevel: 0.2, noiseType: .pink)
private let reading = Sound(left: 100, right: 104, noiseLevel: 0, noiseType: .pink)
private let bright = Sound(left: 400, right: 410, noiseLevel: 0.6, noiseType: .pink)

@MainActor
struct FavoriteStorageTests {
    private let defaults: UserDefaults

    init() throws {
        // Separate storage, so tests never touch the app's own favorites.
        defaults = try #require(UserDefaults(suiteName: "FavoriteTests-\(UUID().uuidString)"))
    }

    /// What the app would show after closing and reopening.
    private var relaunched: Favorites { Favorites(defaults: defaults) }

    @Test func firstLaunchHasNoFavorites() {
        #expect(relaunched.all.isEmpty)
    }

    @Test func everyChangeSurvivesARelaunch() {
        let favorites = Favorites(defaults: defaults)
        let first = favorites.add(evening, name: "Evening sit")
        let second = favorites.add(reading, name: "Reading")
        let third = favorites.add(bright, name: "Bright")
        #expect(relaunched.all.map(\.name) == ["Evening sit", "Reading", "Bright"], "New ones go at the end")
        #expect(relaunched.all.map(\.sound) == [evening, reading, bright])
        #expect(relaunched.all == favorites.all, "The IDs are the same too")

        favorites.rename(second.id, to: "Books")
        #expect(relaunched.all.map(\.name) == ["Evening sit", "Books", "Bright"])
        #expect(relaunched.all[1].sound == reading)

        favorites.move(from: [2], to: 0)
        #expect(relaunched.all.map(\.name) == ["Bright", "Evening sit", "Books"])

        favorites.delete(first.id)
        #expect(relaunched.all.map(\.name) == ["Bright", "Books"])
        favorites.delete(third.id)
        #expect(relaunched.all.map(\.name) == ["Books"])
        favorites.delete(second.id)
        #expect(relaunched.all.isEmpty)
    }

    @Test func badEntriesAreSkippedAndBadValuesAreCorrected() throws {
        func entry(_ name: String, left: Any, right: Any, noise: Any) -> [String: Any] {
            ["id": UUID().uuidString, "name": name, "sound": ["left": left, "right": right, "noiseLevel": noise]]
        }
        let good = entry("Good", left: 200, right: 206, noise: 0.2)
        var withoutName = good
        withoutName["name"] = nil
        var withBadID = good
        withBadID["id"] = "?"
        let stored: [Any] = [
            good, withoutName, withBadID, entry("Bad", left: "low", right: 206, noise: 0.2), "text", 5, NSNull(), [good],
            entry("Too much", left: 5, right: 9_999, noise: 3), entry("Too little", left: 200.04, right: 206, noise: -1),
        ]
        defaults.set(try JSONSerialization.data(withJSONObject: stored), forKey: "favorites")

        let all = relaunched.all
        #expect(all.map(\.name) == ["Good", "Too much", "Too little"])
        #expect(all.map(\.sound) == [
            evening,
            Sound(left: 40, right: 1_000, noiseLevel: 1, noiseType: .pink),
            Sound(left: 200, right: 206, noiseLevel: 0, noiseType: .pink),
        ])
    }

    /// Exactly what the app stored before favorites had a noise type.
    private static let olderFavorites = """
    [{"id":"5E2B7E0C-6C38-4F0B-9C0A-0D6A3C1B7F11","name":"Evening sit",\
    "sound":{"left":200,"right":206,"noiseLevel":0.2}},\
    {"id":"A1F0C3D2-1B7E-4E59-8D53-7C2F9B60E422","name":"Reading","sound":{"left":100,"right":104,"noiseLevel":0}},\
    {"id":"0C9D4B1A-93E6-4B0E-A2B7-F5D8C7E61933","name":"Bright","sound":{"left":432.5,"right":428.1,"noiseLevel":0.6}}]
    """

    @Test func favoritesFromBeforeNoiseTypesArePink() throws {
        defaults.set(Data(Self.olderFavorites.utf8), forKey: "favorites")
        let favorites = relaunched
        #expect(favorites.all.map(\.name) == ["Evening sit", "Reading", "Bright"])
        #expect(favorites.all.map(\.id.uuidString) == [
            "5E2B7E0C-6C38-4F0B-9C0A-0D6A3C1B7F11", "A1F0C3D2-1B7E-4E59-8D53-7C2F9B60E422",
            "0C9D4B1A-93E6-4B0E-A2B7-F5D8C7E61933",
        ])
        #expect(favorites.all.map(\.sound) == [
            evening, reading, Sound(left: 432.5, right: 428.1, noiseLevel: 0.6, noiseType: .pink),
        ])

        // They match the settings that the older version stored, which have no type either.
        defaults.set(200.0, forKey: "leftFrequency")
        defaults.set(206.0, forKey: "rightFrequency")
        defaults.set(0.2, forKey: "noiseLevel")
        #expect(favorites.match(for: Settings(from: defaults).sound)?.name == "Evening sit")

        // Storing them again keeps everything.
        favorites.add(bright, name: "New")
        #expect(relaunched.all == favorites.all)
        #expect(relaunched.all.prefix(3).map(\.sound.noiseType) == [.pink, .pink, .pink])
    }

    @Test func aBadNoiseTypeIsPinkAndLosesNothing() throws {
        func entry(_ name: String, _ type: Any) -> [String: Any] {
            ["id": UUID().uuidString, "name": name,
             "sound": ["left": 200, "right": 206, "noiseLevel": 0.2, "noiseType": type]]
        }
        let bad: [Any] = [5, 255, 256, -1, 2.5, "brown", NSNull(), [2], ["type": 2]]
        let stored = [entry("First", 4)] + bad.map { entry("Bad", $0) } + [entry("Last", 2)]
        defaults.set(try JSONSerialization.data(withJSONObject: stored), forKey: "favorites")

        let all = relaunched.all
        #expect(all.map(\.name) == ["First"] + bad.map { _ in "Bad" } + ["Last"])
        #expect(all.map(\.sound.noiseType) == [.oceanSurf] + bad.map { _ in .pink } + [.brown])
        #expect(all.allSatisfy { $0.sound.left == 200 && $0.sound.noiseLevel == 0.2 })
    }

    @Test func everyNoiseTypeSurvivesARelaunch() {
        let favorites = Favorites(defaults: defaults)
        for type in NoiseType.allCases {
            favorites.add(Sound(left: 200, right: 206, noiseLevel: 0.2, noiseType: type), name: type.name)
        }
        #expect(relaunched.all == favorites.all)
        #expect(relaunched.all.map(\.sound.noiseType) == NoiseType.allCases)
    }

    @Test func unreadableDataIsKeptUntilTheFirstChange() {
        let unreadable = Data("not favorites".utf8)
        defaults.set(unreadable, forKey: "favorites")
        let favorites = Favorites(defaults: defaults)
        #expect(favorites.all.isEmpty)
        favorites.delete(UUID())
        #expect(defaults.data(forKey: "favorites") == unreadable, "Nothing changed, so nothing is written")

        favorites.add(evening, name: "Evening sit")
        #expect(relaunched.all == favorites.all)

        defaults.set("text", forKey: "favorites")
        #expect(relaunched.all.isEmpty)
        #expect(defaults.string(forKey: "favorites") == "text")
    }
}

@MainActor
struct FavoriteNameTests {
    private let favorites: Favorites

    init() throws {
        favorites = Favorites(defaults: try #require(UserDefaults(suiteName: "FavoriteTests-\(UUID().uuidString)")))
    }

    @Test(arguments: [
        ((200.0, 206.0), "6 Hz beat"),
        ((200, 206.5), "6.5 Hz beat"),
        ((200, 200), "0 Hz beat"),
        ((206, 200), "6 Hz beat"),
        ((432.5, 428.1), "4.4 Hz beat"),
        ((40, 999.5), "959.5 Hz beat"),
    ])
    func suggestedNameIsTheBeat(tones: (Double, Double), name: String) {
        #expect(favorites.suggestedName(for: Sound(left: tones.0, right: tones.1, noiseLevel: 0, noiseType: .pink)) == name)
    }

    @Test func suggestedNameSkipsTakenNames() {
        favorites.add(evening, name: "6 HZ BEAT")
        #expect(favorites.suggestedName(for: evening) == "6 Hz beat 2")
        favorites.add(bright, name: "6 hz beat 2")
        #expect(favorites.suggestedName(for: evening) == "6 Hz beat 3")
        #expect(favorites.suggestedName(for: reading) == "4 Hz beat", "Other names don't matter")
    }

    @Test(arguments: ["", "   ", "\n \t"])
    func blankNames(blank: String) {
        let favorite = favorites.add(evening, name: blank)
        #expect(favorite.name == "6 Hz beat", "Saving uses the suggestion")
        favorites.rename(favorite.id, to: blank)
        #expect(favorites.all.map(\.name) == ["6 Hz beat"], "Renaming changes nothing")
    }

    @Test func namesAreTrimmedAndLimited() {
        func saved(_ name: String) -> String { favorites.add(evening, name: name).name }
        #expect(saved(" \n Evening  sit\n ") == "Evening  sit")
        #expect(saved(String(repeating: "a", count: 40)) == String(repeating: "a", count: 40))
        #expect(saved("  " + String(repeating: "a", count: 41)) == String(repeating: "a", count: 40))
        #expect(saved(String(repeating: "a", count: 39) + " b") == String(repeating: "a", count: 39), "No space is left at the cut")
        // Each family is one character made of seven code points.
        #expect(saved(String(repeating: "👨‍👩‍👧‍👦", count: 41)) == String(repeating: "👨‍👩‍👧‍👦", count: 40))
    }

    @Test func typedNamesMayRepeat() {
        let first = favorites.add(evening, name: "Same")
        let second = favorites.add(reading, name: "Same")
        #expect(favorites.all.map(\.name) == ["Same", "Same"])
        favorites.rename(second.id, to: "Other")
        #expect(favorites.all.map(\.name) == ["Same", "Other"])
        favorites.rename(second.id, to: "Same")
        favorites.delete(second.id)
        #expect(favorites.all == [first])
    }
}

@MainActor
struct FavoriteMatchTests {
    private let defaults: UserDefaults

    init() throws {
        defaults = try #require(UserDefaults(suiteName: "FavoriteTests-\(UUID().uuidString)"))
    }

    @Test func everyNoiseLevelMatchesAfterARelaunch() {
        for percent in 0...100 {
            // Two ways to reach the same percentage that can differ in the last digit.
            for level in [Double(percent) * 0.01, Double(percent) / 100] {
                let defaults = defaults
                defaults.removeObject(forKey: "favorites")
                var settings = Settings()
                settings.noiseLevel = level
                settings.save(to: defaults)
                let favorite = Favorites(defaults: defaults).add(settings.sound, name: "Saved")

                let relaunched = Favorites(defaults: defaults)
                #expect(relaunched.match(for: Settings(from: defaults).sound) == favorite, "\(percent)%")
                settings.noiseLevel = level > 0.5 ? level - 0.01 : level + 0.01
                #expect(relaunched.match(for: settings.sound) == nil, "\(percent)% and 1% away")
            }
        }
    }

    @Test func onlyTheSameTonesMatch() {
        let favorites = Favorites(defaults: defaults)
        let favorite = favorites.add(Sound(left: 200.3, right: 206.7, noiseLevel: 0.2, noiseType: .pink), name: "Saved")
        var settings = Settings()
        settings.leftFrequency = 200.1 + 0.2
        settings.rightFrequency = 206.7
        #expect(favorites.match(for: settings.sound) == favorite)

        for (left, right) in [(200.4, 206.7), (200.2, 206.7), (200.3, 206.8), (200.3, 206.6), (206.7, 200.3)] {
            settings.leftFrequency = left
            settings.rightFrequency = right
            #expect(favorites.match(for: settings.sound) == nil, "\(left) and \(right) Hz")
        }
    }

    @Test func onlyTheSameNoiseTypeMatches() {
        let favorites = Favorites(defaults: defaults)
        var settings = Settings()
        for type in NoiseType.allCases {
            settings.noiseType = type
            #expect(favorites.match(for: settings.sound) == nil, "The earlier ones are other types")
            let favorite = favorites.add(settings.sound, name: type.name)
            #expect(favorites.match(for: settings.sound) == favorite)
        }
    }

    @Test func noiseTypesAllMatchAtZero() {
        let favorites = Favorites(defaults: defaults)
        var settings = Settings()
        settings.noiseType = .oceanSwells
        settings.noiseLevel = 0
        let favorite = favorites.add(settings.sound, name: "Quiet")
        for type in NoiseType.allCases {
            settings.noiseType = type
            #expect(favorites.match(for: settings.sound) == favorite)
        }
    }

    @Test func aFavoriteAtZeroLeavesTheNoiseTypeAlone() {
        var settings = Settings()
        settings.noiseType = .oceanSurf
        settings.sound = reading
        #expect(settings.noiseType == .oceanSurf && settings.noiseLevel == 0)
        #expect(settings.sound == reading, "So the star fills in")

        settings.sound = Sound(left: 200, right: 206, noiseLevel: 0.4, noiseType: .brown)
        #expect(settings.noiseType == .brown)
    }

    @Test(arguments: [
        (0.2, NoiseType.white, "White 20%", "white noise 20 percent"),
        (0.2, .pink, "Pink 20%", "pink noise 20 percent"),
        (0.2, .brown, "Brown 20%", "brown noise 20 percent"),
        (1, .oceanSwells, "Ocean swells 100%", "ocean swells 100 percent"),
        (0.2, .oceanSurf, "Ocean surf 20%", "ocean surf 20 percent"),
        (0, .oceanSurf, "Noise 0%", "noise 0 percent"),
        (0, .pink, "Noise 0%", "noise 0 percent"),
        (0.004, .brown, "Noise 0%", "noise 0 percent"),
    ])
    func wordingNamesTheNoise(level: Double, type: NoiseType, text: String, spoken: String) {
        let sound = Sound(left: 200, right: 206, noiseLevel: level, noiseType: type)
        #expect(sound.text == "Left 200 · Right 206 · \(text)")
        #expect(sound.spokenText == "left 200 hertz, right 206 hertz, \(spoken)")
        #expect(Favorite.suggestedName(for: sound, avoiding: []) == "6 Hz beat")
    }

    @Test func theTimerPlaysNoPart() {
        let favorites = Favorites(defaults: defaults)
        var settings = Settings()
        let favorite = favorites.add(settings.sound, name: "Saved")
        for minutes in Settings.timerOptions {
            for ending in [SessionEnding.sleep, .wake] {
                settings.timerMinutes = minutes
                settings.ending = ending
                #expect(favorites.match(for: settings.sound) == favorite)
            }
        }
    }
}
