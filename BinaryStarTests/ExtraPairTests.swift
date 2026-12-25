//
//  ExtraPairTests.swift
//  BinaryStarTests
//

import Foundation
import Testing
@testable import BinaryStar

private func pair(_ left: Double, _ right: Double) -> TonePair {
    TonePair(left: left, right: right)
}

private func settings(_ left: Double, _ right: Double) -> Settings {
    var settings = Settings()
    settings.leftFrequency = left
    settings.rightFrequency = right
    return settings
}

@MainActor
struct ExtraPairStorageTests {
    private let defaults: UserDefaults

    init() throws {
        defaults = try #require(UserDefaults(suiteName: "ExtraPairTests-\(UUID().uuidString)"))
    }

    @Test func missingValuesMeanOffAndNeverSet() {
        let settings = Settings(from: defaults)
        #expect(settings.secondPair == ExtraPair() && settings.thirdPair == ExtraPair())
        #expect(!settings.secondPair.isOn && settings.secondPair.tones == nil)
        #expect(settings.extraTones.isEmpty)

        settings.save(to: defaults)
        #expect(Settings(from: defaults) == settings, "Still never set after storing them")
        #expect(defaults.object(forKey: "secondPairLeft") == nil)
    }

    @Test func everythingSurvivesARelaunch() {
        let player = Player(defaults: defaults)
        player.settings.secondPair = ExtraPair(pair(310.5, 299.5), isOn: true)
        player.settings.thirdPair = ExtraPair(pair(500, 506), isOn: false)
        let relaunched = Player(defaults: defaults)
        #expect(relaunched.settings == player.settings)
        #expect(relaunched.settings.secondPair.playing == pair(310.5, 299.5))
        #expect(relaunched.settings.thirdPair.tones == pair(500, 506) && relaunched.settings.thirdPair.playing == nil)
        #expect(relaunched.beats.text == "6 + 11 Hz beats")

        #expect(defaults.bool(forKey: "secondPairIsOn") && !defaults.bool(forKey: "thirdPairIsOn"))
        #expect(defaults.double(forKey: "secondPairLeft") == 310.5 && defaults.double(forKey: "secondPairRight") == 299.5)
        #expect(defaults.double(forKey: "thirdPairLeft") == 500 && defaults.double(forKey: "thirdPairRight") == 506)
    }

    @Test func storedValuesAreCorrected() {
        defaults.set(true, forKey: "secondPairIsOn")
        defaults.set(5, forKey: "secondPairLeft")
        defaults.set(9_999, forKey: "secondPairRight")
        defaults.set(true, forKey: "thirdPairIsOn")
        defaults.set(300.04, forKey: "thirdPairLeft")
        defaults.set(306.26, forKey: "thirdPairRight")
        #expect(Settings(from: defaults).extraTones == [pair(40, 1_000), pair(300, 306.3)])
    }

    /// Launch arguments are text, even when they look like numbers.
    @Test func textIsReadAsANumberOrAsNeverSet() {
        defaults.set("YES", forKey: "secondPairIsOn")
        defaults.set("300", forKey: "secondPairLeft")
        defaults.set("306.5", forKey: "secondPairRight")
        #expect(Settings(from: defaults).secondPair == ExtraPair(pair(300, 306.5), isOn: true))

        for unreadable in ["none", "", "nan", "inf", Data()] as [Any] {
            defaults.set(unreadable, forKey: "secondPairLeft")
            #expect(Settings(from: defaults).secondPair == ExtraPair(), "\(unreadable)")
        }
        defaults.removeObject(forKey: "secondPairLeft")
        #expect(Settings(from: defaults).secondPair == ExtraPair(), "One frequency isn't enough")
    }
}

struct StartingValueTests {
    private func startingValues(_ settings: Settings) -> [TonePair?] {
        var settings = settings
        for position in ExtraPair.Position.allCases { settings.switchPair(position, on: true) }
        return [settings.secondPair.playing, settings.thirdPair.playing]
    }

    @Test(arguments: [
        ((200.0, 206.0), (300.0, 306.0), (500.0, 506.0), "The usual settings"),
        ((100, 104), (300, 304), (500, 504), "The tape-like setup"),
        ((206, 200), (500, 494), (100, 94), "The right ear stays lower. 300 is only 94 from 206"),
        ((200, 190), (300, 290), (500, 490), "The right ear stays lower"),
        ((200, 200), (300, 306), (500, 506), "No beat, so 6 Hz"),
        ((200, 230.1), (500, 506), (100, 106), "Too far apart, so 6 Hz. The right ear is too close to 300"),
        ((500, 440), (300, 306), (100, 106), "Too far apart the other way, so 6 Hz with the right ear higher"),
        ((200, 230), (300, 330), (500, 530), "30 Hz still counts"),
        ((300, 306), (500, 506), (100, 106), "300 is taken"),
        ((200.1, 206.4), (500, 506.3), (100, 106.3), "300 is 99.9 away"),
        ((200, 206.3), (300, 306.3), (500, 506.3), "Exactly 100 away, whatever the rounding"),
    ] as [((Double, Double), (Double, Double), (Double, Double), String)])
    func newPairsKeepTheBeatAndTheirDistance(
        first: (Double, Double), second: (Double, Double), third: (Double, Double), reason: String
    ) {
        #expect(startingValues(settings(first.0, first.1)) == [pair(second.0, second.1), pair(third.0, third.1)], "\(reason)")
    }

    @Test func theThirdPairAloneStartsWhereTheSecondWould() {
        var settings = settings(200, 206)
        settings.switchPair(.third, on: true)
        #expect(settings.secondPair == ExtraPair())
        #expect(settings.thirdPair.playing == pair(300, 306))
        settings.switchPair(.second, on: true)
        #expect(settings.secondPair.playing == pair(500, 506))
    }

    @Test func onlyPairsThatAreOnGetInTheWay() {
        var settings = settings(200, 206)
        settings.secondPair = ExtraPair(pair(300, 306), isOn: false)
        settings.switchPair(.third, on: true)
        #expect(settings.thirdPair.playing == pair(300, 306))
    }

    @Test func threeHundredIsTheLastResort() {
        // Each of these four tones is close to one of the four choices.
        var settings = settings(310, 510)
        settings.secondPair = ExtraPair(pair(110, 710), isOn: true)
        settings.switchPair(.third, on: true)
        #expect(settings.thirdPair.playing == pair(300, 306))
        #expect(settings.hasCloseTones(.third))
    }

    @Test func aPairRemembersItsOwnValues() {
        var settings = settings(200, 206)
        settings.switchPair(.second, on: true)
        settings.secondPair = ExtraPair(pair(450, 440.5), isOn: true)
        settings.switchPair(.second, on: false)
        #expect(settings.secondPair.playing == nil && settings.secondPair.tones == pair(450, 440.5))
        settings.leftFrequency = 100
        settings.rightFrequency = 104
        settings.switchPair(.second, on: true)
        #expect(settings.secondPair.playing == pair(450, 440.5), "The first pair doesn't change it")
        settings.switchPair(.second, on: true)
        #expect(settings.secondPair.playing == pair(450, 440.5))
    }
}

struct CloseToneTests {
    private func hints(_ first: TonePair, _ second: ExtraPair, _ third: ExtraPair = ExtraPair()) -> [ExtraPair.Position] {
        var settings = settings(first.left, first.right)
        settings.secondPair = second
        settings.thirdPair = third
        return ExtraPair.Position.allCases.filter(settings.hasCloseTones)
    }
    private func on(_ left: Double, _ right: Double) -> ExtraPair { ExtraPair(pair(left, right), isOn: true) }
    private func off(_ left: Double, _ right: Double) -> ExtraPair { ExtraPair(pair(left, right), isOn: false) }

    @Test func theLimitIsAHundredHertzInEitherEar() {
        // Awkward starting points give differences such as 99.99999999999997.
        for base in [200.0, 200.1, 333.7, 401.3, 899.9] {
            for direction in [1.0, -1] {
                let far = base > 800 ? 300.0 : 950
                #expect(hints(pair(base, 500), on(base + 100 * direction, far)) == [], "Left, from \(base)")
                #expect(hints(pair(base, 500), on(base + 99.9 * direction, far)) == [.second], "Left, from \(base)")
                #expect(hints(pair(500, base), on(far, base + 100 * direction)) == [], "Right, from \(base)")
                #expect(hints(pair(500, base), on(far, base + 99.9 * direction)) == [.second], "Right, from \(base)")
            }
        }
        #expect(hints(pair(200, 206), on(200, 206)) == [.second], "Equal tones")
        #expect(hints(pair(200, 600), on(600, 200)) == [], "Tones in different ears never meet")
    }

    @Test func aPairThatIsOffNeverCounts() {
        #expect(hints(pair(200, 206), off(200, 206)) == [])
        #expect(hints(pair(200, 206), off(500, 506), on(500, 506)) == [])
        #expect(hints(pair(200, 206), on(500, 506), off(500, 506)) == [])
    }

    @Test func theHintIsUnderTheRightPair() {
        #expect(hints(pair(200, 206), on(300, 306), on(500, 506)) == [])
        #expect(hints(pair(200, 206), on(210, 220), on(500, 506)) == [.second])
        #expect(hints(pair(200, 206), on(500, 506), on(210, 220)) == [.third])
        #expect(hints(pair(200, 206), on(500, 506), on(550, 556)) == [.third], "Close to each other")
        #expect(hints(pair(200, 206), on(210, 220), on(250, 260)) == [.second, .third])
    }
}

struct WakeExplanationTests {
    @Test func wakeNamesOneBeatOrSeveral() {
        let widens = pair(200, 206)
        let stays = pair(500, 530)
        let onlyFades = "Fades out over the last 10 seconds. "
        for (pairs, text) in [
            ([widens], "Widens the beat to 16 Hz over the last 3 minutes, then fades out."),
            ([stays], onlyFades + "The beat is already 16 Hz or faster."),
            ([widens, pair(300, 310)], "Widens the beats to 16 Hz over the last 3 minutes, then fades out."),
            ([stays, widens], "Widens the beats to 16 Hz over the last 3 minutes, then fades out."),
            ([stays, pair(300, 316)], onlyFades + "The beats are already 16 Hz or faster."),
            ([stays, stays, stays], onlyFades + "The beats are already 16 Hz or faster."),
        ] {
            #expect(SessionEnding.wake.explanation(for: pairs) == text)
            #expect(SessionEnding.sleep.explanation(for: pairs) == "Fades to silence over the last 2 minutes.")
        }
    }
}
