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
        for base in [200.0, 200.1, 333.7, 401.3] {
            for direction in [1.0, -1] {
                let far = 950.0
                #expect(hints(pair(base, 500), on(base + 100 * direction, far)) == [], "Left, from \(base)")
                #expect(hints(pair(base, 500), on(base + 99.9 * direction, far)) == [.second], "Left, from \(base)")
                #expect(hints(pair(500, base), on(far, base + 100 * direction)) == [], "Right, from \(base)")
                #expect(hints(pair(500, base), on(far, base + 99.9 * direction)) == [.second], "Right, from \(base)")
            }
        }
        #expect(hints(pair(200, 206), on(200, 206)) == [.second], "Equal tones")
        #expect(hints(pair(200, 600), on(600, 200)) == [], "Tones in different ears never meet")
    }

    /// Above 500 Hz, the limit is 20% of the frequency halfway between the tones.
    @Test(arguments: [
        (200.0, 299.9, true), (200, 300, false),
        (450, 550, false), // The two limits meet here.
        (500, 600, true), (500, 611.1, true), (500, 611.2, false),
        (540, 659.9, true), (540, 660, false), // Exactly 20% of 600
        (700, 855.5, true), (700, 855.6, false),
        (736.2, 899.9, false), (736.3, 899.9, true), (799.9, 899.9, true),
        (818.1, 1_000, false), (818.2, 1_000, true),
    ])
    func higherTonesNeedMoreSpace(tone: Double, other: Double, isClose: Bool) {
        let expected: [ExtraPair.Position] = isClose ? [.second] : []
        for (one, two) in [(tone, other), (other, tone)] {
            // The other ear gets two tones that are as far apart as they can be.
            #expect(hints(pair(one, 40), on(two, 1_000)) == expected, "Left, \(one) and \(two)")
            #expect(hints(pair(40, one), on(1_000, two)) == expected, "Right, \(one) and \(two)")
            #expect(hints(pair(one, one), on(two, two)) == expected, "Both, \(one) and \(two)")
        }
    }

    @Test func higherTonesInDifferentEarsNeverMeet() {
        #expect(hints(pair(850, 500), on(500, 850)) == [])
        #expect(hints(pair(1_000, 700), on(700, 1_000), on(400, 400)) == [])
    }

    @Test func theUsualSetupsHaveNoWarnings() {
        #expect(hints(pair(200, 206), on(300, 306), on(500, 506)) == [])
        #expect(hints(pair(100, 104), on(300, 304), on(500, 504)) == [])
        let starts = [100.0, 300, 500, 700]
        for first in starts {
            for second in starts where second != first {
                for third in starts where third != first && third != second {
                    #expect(hints(pair(first, first + 6), on(second, second + 6), on(third, third + 6)) == [])
                }
            }
        }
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

struct ClearSpotTests {
    private func layered(_ pairs: [(Double, Double)]) -> Settings {
        var settings = settings(pairs[0].0, pairs[0].1)
        for (position, tones) in zip(ExtraPair.Position.allCases, pairs.dropFirst()) {
            settings[position] = ExtraPair(pair(tones.0, tones.1), isOn: true)
        }
        return settings
    }

    @Test(arguments: [
        ((210.0, 220.0), [(200.0, 206.0)], (300.0, 310.0)),
        ((210, 220), [(200, 206), (300, 306)], (96, 106)),
        ((110, 100), [(200, 206)], (100, 90)),
        ((210.5, 216.5), [(200, 206)], (300, 306)),
        ((200, 206), [(200, 206)], (300, 306)), // 100/106 is equally near.
        ((550, 556), [(200, 206), (500, 506)], (613, 619)),
        ((800, 806), [(700, 706)], (857, 863)),
        ((950, 956), [(1_000, 994)], (807, 813)),
        ((45, 51), [(100, 106)], (200, 206)),
    ] as [((Double, Double), [(Double, Double)], (Double, Double))])
    func aPairMovesToTheNearestClearSpot(
        from start: (Double, Double), others: [(Double, Double)], to end: (Double, Double)
    ) {
        var arrangements = [(others.count == 1 ? ExtraPair.Position.second : .third, layered(others + [start]))]
        // Between two others, the second pair ends in the same place if it has a warning.
        if others.count == 2 {
            let settings = layered([others[0], start, others[1]])
            if settings.hasCloseTones(.second) { arrangements.append((.second, settings)) }
        }
        for (position, before) in arrangements {
            var after = before
            #expect(after.moveToClearSpot(position) == pair(end.0, end.1))
            var expected = before
            expected[position] = ExtraPair(pair(end.0, end.1), isOn: true)
            #expect(after == expected, "Nothing else changes")
        }
    }

    @Test(arguments: [
        [(100.0, 1_000.0), (40.0, 1_000.0)], // Its ears are too far apart to move at all.
        [(135, 550), (330, 820), (300, 330)],
    ])
    func somePairsHaveNoClearSpot(pairs: [(Double, Double)]) {
        let position = pairs.count == 2 ? ExtraPair.Position.second : .third
        var settings = layered(pairs)
        let before = settings
        #expect(settings.hasCloseTones(position))
        #expect(settings.clearSpot(for: position) == nil)
        #expect(settings.moveToClearSpot(position) == nil && settings == before)
    }

    @Test func pairsWithoutAWarningOfferNoMove() {
        #expect(layered([(200, 206), (300, 306)]).clearSpot(for: .second) == nil, "It's clear")
        #expect(layered([(200, 206), (300, 306)]).clearSpot(for: .third) == nil, "It was never on")

        var settings = layered([(200, 206), (210, 220), (220, 226)])
        #expect(settings.clearSpot(for: .second) != nil && settings.clearSpot(for: .third) != nil)
        settings.switchPair(.second, on: false)
        #expect(settings.clearSpot(for: .second) == nil, "It's off")
        #expect(settings.clearSpot(for: .third) == pair(300, 306), "It's clear of the only pair that's still on")

        // The third pair has the warning when the extra pairs are close to each other.
        let pairs = layered([(200, 206), (500, 506), (550, 556)])
        #expect(pairs.clearSpot(for: .second) == nil && pairs.clearSpot(for: .third) == pair(613, 619))
    }

    @Test func movingTheSecondPairAvoidsTheThird() {
        var settings = layered([(200, 206), (210, 216), (310, 316)])
        #expect(settings.moveToClearSpot(.second) == pair(100, 106), "300/306 is clear of the first pair, but not the third")
        #expect(!settings.hasAnyCloseTones)
    }

    /// Tries many settings, always the same ones, against a search of every whole number.
    @Test func everyMoveIsTheSmallestThatKeepsTheBeat() throws {
        var random = SeededGenerator(state: 2_026)
        func tones() -> (Double, Double) {
            let left = Double(Int.random(in: 400...10_000, using: &random)) / 10
            let beat = switch Int.random(in: 0..<10, using: &random) {
            case 0: 0.0
            case 1...3: Double(Int.random(in: -30...30, using: &random))
            case 4...8: Double(Int.random(in: -300...300, using: &random)) / 10
            default: Double(Int.random(in: -9_600...9_600, using: &random)) / 10
            }
            return (left, left + beat)
        }

        var moves = 0, lowered = 0, stuck = 0, evenBeats = 0
        for _ in 0..<600 {
            let before = layered([tones(), tones(), tones()])
            for position in ExtraPair.Position.allCases where before.hasCloseTones(position) {
                let start = try #require(before[position].playing)
                let others = [before.tones] + ExtraPair.Position.allCases.filter { $0 != position }.compactMap { before[$0].playing }
                // Every whole number for the left ear that keeps the right one in range and is clear.
                let clear = (40...1_000).map(Double.init).filter { left in
                    let right = ((left + start.right - start.left) * 10).rounded() / 10
                    return (40...1_000).contains(right) && !others.contains(where: pair(left, right).isClose)
                }

                var after = before
                guard let end = after.moveToClearSpot(position) else {
                    #expect(clear.isEmpty && after == before, "\(before)")
                    stuck += 1
                    continue
                }
                let distance = abs(end.left - start.left)
                #expect(clear.contains(end.left), "It's a whole number that's in range and clear, from \(before)")
                #expect(clear.allSatisfy { left in
                    abs(left - start.left) > distance || (abs(left - start.left) == distance && left <= end.left)
                }, "Nothing nearer is clear, from \(before)")
                #expect(Frequency.range.contains(end.left) && Frequency.range.contains(end.right))
                #expect(Beat(end) == Beat(start))
                #expect((end.right > end.left) == (start.right > start.left) && (end.right < end.left) == (start.right < start.left))
                #expect(!after.hasCloseTones(position) && !others.contains(where: end.isClose))

                var expected = before
                expected[position] = ExtraPair(end, isOn: true)
                #expect(after == expected, "Nothing else changes")
                moves += 1
                if start.right < start.left { lowered += 1 }
                if start.right == start.left { evenBeats += 1 }
            }
        }
        #expect(moves > 300 && lowered > 100 && evenBeats > 20 && stuck > 5, "\(moves), \(lowered), \(evenBeats), \(stuck)")
    }
}

struct AnyCloseToneTests {
    @Test func theSignShowsWheneverTheSheetHasAWarning() {
        var settings = settings(200, 206)
        #expect(!settings.hasAnyCloseTones, "No extra pairs")
        settings.switchPair(.second, on: true)
        settings.switchPair(.third, on: true)
        #expect(!settings.hasAnyCloseTones)

        settings.leftFrequency = 210
        #expect(settings.hasAnyCloseTones && settings.hasCloseTones(.second), "The first pair came too close")
        settings.leftFrequency = 200
        #expect(!settings.hasAnyCloseTones)

        settings.thirdPair = ExtraPair(pair(350, 356), isOn: true)
        #expect(settings.hasAnyCloseTones && !settings.hasCloseTones(.second), "Only the third pair has a warning")
        settings.switchPair(.second, on: false)
        #expect(!settings.hasAnyCloseTones, "The pair it was too close to is off")
        settings.rightFrequency = 300
        #expect(settings.hasAnyCloseTones, "The right ear counts too")
        settings.switchPair(.third, on: false)
        #expect(!settings.hasAnyCloseTones, "The pair with the warning is off")
    }
}

/// Always gives the same numbers. This is SplitMix64.
private struct SeededGenerator: RandomNumberGenerator {
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var value = state
        value = (value ^ (value >> 30)) &* 0xBF58_476D_1CE4_E5B9
        value = (value ^ (value >> 27)) &* 0x94D0_49BB_1331_11EB
        return value ^ (value >> 31)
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
