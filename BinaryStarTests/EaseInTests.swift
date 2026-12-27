//
//  EaseInTests.swift
//  BinaryStarTests
//

import Foundation
import SwiftUI
import Testing
import UIKit
@testable import BinaryStar

private func pair(_ left: Double, _ right: Double) -> TonePair { TonePair(left: left, right: right) }

private func settings(minutes: Int = 0, ending: SessionEnding = .sleep, _ pairs: [TonePair] = [pair(200, 206)]) -> Settings {
    var settings = Settings()
    settings.sound = Sound(
        left: pairs[0].left, right: pairs[0].right, noiseLevel: 0.2, noiseType: .pink, extraPairs: Array(pairs.dropFirst())
    )
    settings.timerMinutes = minutes
    settings.ending = ending
    settings.easesIn = true
    return settings
}

struct EaseInCurveTests {
    /// Minutes on the timer, and how many seconds the slide takes.
    private static let lengths = [(10, 150.0), (20, 300), (30, 450), (45, 600), (60, 600)]

    @Test func everyTimerLengthHasItsSlide() {
        #expect(Self.lengths.map(\.0) == Array(Settings.timerOptions.dropFirst()))
        for (minutes, seconds) in Self.lengths {
            let length = settings(minutes: minutes).sessionLength
            #expect(EaseIn.duration(sessionLength: length) == seconds)
            func amount(after played: Double) -> Double { EaseIn.amount(sessionLength: length, remaining: length - played) }
            #expect(amount(after: 0) == 1 && amount(after: seconds / 2) == 0.5)
            #expect(amount(after: seconds - 1) > 0)
            #expect(amount(after: seconds) == 0 && amount(after: length) == 0, "Exactly none")
        }
    }

    @Test func withoutATimerThereIsNone() {
        let length = settings(minutes: 0).sessionLength
        #expect(EaseIn.amount(sessionLength: length, remaining: .infinity) == 0)
        #expect(EaseIn.amount(sessionLength: .infinity, remaining: 600) == 0)
    }

    @Test(arguments: [(1_200.0, 75.0), (600, 37.5)])
    func theAmountsMatchThePlan(length: Double, step: Double) {
        for (index, (amount, right)) in [(1.0, 212.0), (0.84375, 211.0625), (0.5, 209), (0.15625, 206.9375), (0, 206), (0, 206)].enumerated() {
            let actual = EaseIn.amount(sessionLength: length, remaining: length - Double(index) * step)
            #expect(abs(actual - amount) < 1e-12)
            let tones = pair(200, 206).moved(toWakeBy: 0, toEaseInBy: actual)
            #expect(tones.left == 200 && abs(tones.right - right) < 1e-9)
        }
    }

    @Test(arguments: [SessionEnding.sleep, .wake])
    func itIsAlwaysOverBeforeTheEndingBegins(ending: SessionEnding) {
        for (minutes, _) in Self.lengths {
            let length = settings(minutes: minutes).sessionLength
            for remaining in stride(from: 0, through: length, by: 0.25) {
                let isEnding = ending.gain(remaining: remaining) < 1 || ending.wakeAmount(remaining: remaining) > 0
                let isEasingIn = EaseIn.amount(sessionLength: length, remaining: remaining) > 0
                if isEnding, isEasingIn { Issue.record("Both with \(remaining) of \(length) seconds left") }
            }
        }
    }
}

struct EaseInToneTests {
    @Test(arguments: [
        (pair(200, 206), pair(200, 212), "The right starts higher"),
        (pair(206, 200), pair(206, 194), "The right starts lower"),
        (pair(200, 200.5), pair(200, 212), "A very slow beat"),
        (pair(988, 990), pair(988, 1_000), "Just fits"),
        (pair(52, 50), pair(52, 40), "Just fits at the bottom"),
        (pair(990, 995), pair(983, 995), "Too high, so the left moves"),
        (pair(45, 42), pair(54, 42), "Too low, so the left moves"),
        (pair(200, 212), pair(200, 212), "Already 12 Hz"),
        (pair(200, 230), pair(200, 230), "Already faster"),
        (pair(230, 200), pair(230, 200), "Already faster, the other way"),
        (pair(200, 200), pair(200, 200), "No beat"),
        (pair(1_000, 1_000), pair(1_000, 1_000), "No beat at the very top"),
    ])
    func theStartMovesTheCorrectEar(chosen: TonePair, start: TonePair, reason: String) {
        #expect(chosen.atEaseIn == start, "\(reason)")
    }

    /// Every beat from 0 to 20 Hz in steps of a tenth, which can't all be stored exactly.
    @Test func theStartIsInRangeAndMovesOnlyOneEar() {
        var problems: [String] = []
        for left in stride(from: 40.0, through: 1_000, by: 1.7).map(Frequency.allowed) + [1_000] {
            for tenths in -200...200 {
                let right = Frequency.allowed(left + Double(tenths) / 10)
                guard Frequency.tenths(right) - Frequency.tenths(left) == tenths else { continue }
                let chosen = pair(left, right), start = chosen.atEaseIn
                let beat = Frequency.tenths(start.right) - Frequency.tenths(start.left)
                let isMoving = (1..<120).contains(abs(tenths))
                let isRight = Frequency.range.contains(start.left) && Frequency.range.contains(start.right)
                    && (start.left == left || start.right == right)
                    && (isMoving ? abs(beat) == 120 && (beat < 0) == (tenths < 0) : start == chosen)
                if !isRight { problems.append("\(chosen) starts at \(start)") }
            }
        }
        #expect(problems.isEmpty, "\(problems.prefix(5))")
    }

    /// Restarting the timer during a Wake ramp has both amounts above 0 for a moment.
    @Test func noMixOfBothAmountsLeavesTheRange() {
        var problems: [String] = []
        for left in stride(from: 40.0, through: 1_000, by: 1) {
            for difference in [-15.9, -12, -6, -0.5, 0, 0.5, 6, 12, 15.9] where Frequency.range.contains(left + difference) {
                let chosen = pair(left, Frequency.allowed(left + difference))
                for wake in stride(from: 0.0, through: 1, by: 0.125) {
                    let tones = chosen.moved(toWakeBy: wake, toEaseInBy: 1 - wake)
                    let range = (Frequency.range.lowerBound - 1e-9)...(Frequency.range.upperBound + 1e-9)
                    if !range.contains(tones.left) || !range.contains(tones.right) { problems.append("\(chosen), \(wake)") }
                }
            }
        }
        #expect(problems.isEmpty, "\(problems.prefix(5))")
    }
}

// MARK: - Settings

@MainActor
struct EaseInSettingsTests {
    private let defaults: UserDefaults

    init() throws {
        defaults = try #require(UserDefaults(suiteName: "EaseInSettingsTests-\(UUID().uuidString)"))
    }

    @Test func itIsOffAtFirstAndSurvivesARelaunch() {
        #expect(!Settings().easesIn && !Settings(from: defaults).easesIn)
        let player = Player(defaults: defaults)
        player.settings.easesIn = true
        #expect(defaults.object(forKey: "easesIn") as? Bool == true)
        #expect(Settings(from: defaults).easesIn && Player(defaults: defaults).settings == player.settings)

        // Turning the timer off, and on again, leaves the switch as it was.
        player.settings.timerMinutes = 10
        player.settings.timerMinutes = 0
        #expect(player.settings.easesIn && Player(defaults: defaults).settings.easesIn)
        player.settings.easesIn = false
        #expect(!Player(defaults: defaults).settings.easesIn)
    }

    @Test func favoritesNeitherStoreItNorChangeIt() throws {
        let favorites = Favorites(defaults: defaults)
        var settings = Settings()
        settings.easesIn = true
        let saved = favorites.add(settings.sound, name: "Saved")
        settings.easesIn = false
        #expect(favorites.match(for: settings.sound) == saved)

        let data = try #require(defaults.data(forKey: "favorites"))
        let entries = try #require(try JSONSerialization.jsonObject(with: data) as? [[String: Any]])
        let sound = try #require(entries.first?["sound"] as? [String: Any])
        #expect(Set(sound.keys) == ["left", "right", "toneVolume", "noiseLevel", "noiseType", "extraPairs"])

        for easesIn in [false, true] {
            settings.easesIn = easesIn
            settings.sound = Sound(left: 100, right: 104, noiseLevel: 0, noiseType: .pink)
            settings.sound = saved.sound
            #expect(settings.easesIn == easesIn)
        }
    }
}

// MARK: - Text

struct EaseInTextTests {
    private static let one = [pair(200, 206)]
    /// One of these moves, and that's enough.
    private static let several = [pair(200, 230), pair(300, 300), pair(500, 503)]
    private static let lengths = [(10, "2.5"), (20, "5"), (30, "7.5"), (45, "10"), (60, "10")]

    private func text(_ settings: Settings, isSpoken: Bool = false) -> String {
        settings.sessionExplanation(minutes: isSpoken ? "minutes" : "min", locale: Locale(identifier: "en_US"))
    }

    @Test(arguments: [one, several])
    func itSaysHowLongTheSlideTakes(pairs: [TonePair]) {
        for (minutes, length) in Self.lengths {
            #expect(text(settings(minutes: minutes, ending: .sleep, pairs))
                == "Eases in from 12 Hz over \(length) min. Fades to silence over the last 2 min.")
            #expect(text(settings(minutes: minutes, ending: .wake, pairs))
                == "Eases in from 12 Hz over \(length) min. Widens to 16 Hz over the last 3 min, then fades out.")
            #expect(text(settings(minutes: minutes, ending: .sleep, pairs), isSpoken: true)
                == "Eases in from 12 Hz over \(length) minutes. Fades to silence over the last 2 minutes.")
            #expect(text(settings(minutes: minutes, ending: .wake, pairs), isSpoken: true)
                == "Eases in from 12 Hz over \(length) minutes. Widens to 16 Hz over the last 3 minutes, then fades out.")
        }
    }

    @Test(arguments: Settings.timerOptions.dropFirst(), [SessionEnding.sleep, .wake])
    func itSaysWhenNoPairWillMove(minutes: Int, ending: SessionEnding) {
        for pairs in [[pair(200, 200)], [pair(200, 212)], [pair(200, 230)], [pair(200, 200), pair(300, 313)],
                      [pair(200, 216), pair(300, 340), pair(500, 480)]] {
            let expected = "No ease-in at \(pairs.count == 1 ? "this beat" : "these beats"). \(ending.explanation(for: pairs))"
            #expect(text(settings(minutes: minutes, ending: ending, pairs)) == expected)
            #expect(text(settings(minutes: minutes, ending: ending, pairs), isSpoken: true) == expected)
        }
    }

    /// The words from before there was an ease-in, on the screen and for VoiceOver.
    @Test(arguments: Settings.timerOptions.dropFirst(), [one, several, [pair(200, 230)], [pair(200, 230), pair(300, 340)]])
    func withTheSwitchOffNothingChanges(minutes: Int, pairs: [TonePair]) {
        for ending in [SessionEnding.sleep, .wake] {
            var settings = settings(minutes: minutes, ending: ending, pairs)
            settings.easesIn = false
            #expect(settings.sessionExplanation == ending.explanation(for: pairs))
            #expect(settings.spokenSessionExplanation == ending.explanation(for: pairs))
        }
    }

    @Test func theLengthIsInThePersonsOwnFormat() {
        let text = settings(minutes: 10).sessionExplanation(minutes: "min", locale: Locale(identifier: "de_DE"))
        #expect(text.hasPrefix("Eases in from 12 Hz over 2,5 min."))
    }
}

@MainActor
struct EaseInLayoutTests {
    private func size(_ view: some View, width: Double = 327, at size: DynamicTypeSize = .large) -> CGSize {
        UIHostingController(rootView: view.dynamicTypeSize(size)).sizeThatFits(in: CGSize(width: width, height: 10_000))
    }

    /// The same widths as in `BeatReadoutTests`.
    @Test(arguments: [327.0, 342, 354])
    func noTextIsTallerThanTodaysLongest(width: Double) {
        func height(_ text: String) -> CGFloat { size(Text(text).font(.footnote), width: width).height }
        let fast = [pair(200, 230), pair(300, 340)]
        let longest = height(SessionEnding.wake.explanation(for: fast))
        #expect(longest < 2.2 * height("A"), "Two lines")
        for minutes in Settings.timerOptions.dropFirst() {
            for ending in [SessionEnding.sleep, .wake] {
                for pairs in [[pair(200, 206)], [pair(200, 206), pair(300, 310)], [pair(200, 200)], [pair(200, 200), pair(300, 300)],
                              [pair(200, 213)], [pair(200, 213), pair(300, 313)], [pair(200, 230)], fast] {
                    let text = settings(minutes: minutes, ending: ending, pairs).sessionExplanation
                    #expect(height(text) <= longest, "\(text)")
                }
            }
        }
    }

    /// The menu as it was before it held a switch.
    private struct PlainPicker: View {
        let minutes: Int

        var body: some View {
            Picker("Timer", selection: .constant(minutes)) {
                ForEach(Settings.timerOptions, id: \.self) { option in
                    Text(option == 0 ? "Off" : "\(option) min").tag(option)
                }
            }
            .pickerStyle(.menu)
        }
    }

    private func menu(_ minutes: Int, easesIn: Bool = false) -> some View {
        TimerMenu(minutes: .constant(minutes), easesIn: .constant(easesIn))
    }

    @Test(arguments: DynamicTypeSize.allCases)
    func theClosedMenuIsAsLargeAsAPlainPicker(textSize: DynamicTypeSize) {
        for minutes in Settings.timerOptions {
            for easesIn in [false, true] {
                #expect(size(menu(minutes, easesIn: easesIn), at: textSize) == size(PlainPicker(minutes: minutes), at: textSize))
            }
        }
    }

    /// Draws both, and compares every pixel.
    @Test(arguments: DynamicTypeSize.allCases)
    func theClosedMenuLooksLikeAPlainPicker(textSize: DynamicTypeSize) throws {
        for minutes in [0, 10, 45] {
            let expected = try pixels(of: PlainPicker(minutes: minutes), at: textSize)
            #expect(expected.contains { $0 & 0xFF > 90 }, "Something is drawn")
            #expect(try pixels(of: menu(minutes), at: textSize) == expected, "\(minutes) minutes")
        }
    }

    /// Uses a real window, because `ImageRenderer` can't draw a system picker.
    private func pixels(of view: some View, at textSize: DynamicTypeSize) throws -> [UInt32] {
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 327, height: 120)
        window.overrideUserInterfaceStyle = .dark
        // At the right edge, as it is in the app.
        let row = view.dynamicTypeSize(textSize).frame(maxWidth: .infinity, alignment: .trailing)
        let host = UIHostingController(rootView: row.ignoresSafeArea())
        host.view.backgroundColor = .black
        window.rootViewController = host
        window.isHidden = false
        defer { window.isHidden = true }
        window.layoutIfNeeded()
        let picture = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        let image = try #require(picture.cgImage)
        var values = [UInt32](repeating: 0, count: image.width * image.height)
        let context = try #require(CGContext(
            data: &values, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return values
    }
}
