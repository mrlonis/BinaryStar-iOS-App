//
//  BinaryStarUITests.swift
//  BinaryStarUITests
//
//  Created by Matthew Lonis on 12/22/26.
//

import Foundation
import Testing
import UIKit
import XCUIAutomation

/// A favorite for the app to start with.
private struct SavedFavorite {
    let name: String
    let left: Double
    let right: Double
    var volume = 1.0
    let noise: Double
    /// Pink.
    var noiseType = 0
    /// Left and right.
    var extraPairs: [(Double, Double)] = []

    /// What VoiceOver says for its row in the list.
    let label: String

    /// The first one matches the settings that every test starts with.
    static let examples = [
        SavedFavorite(
            name: "Evening sit", left: 200, right: 206, noise: 0.2,
            label: "Evening sit, left 200 hertz, right 206 hertz, pink noise 20 percent, 6 hertz beat"
        ),
        SavedFavorite(
            name: "A long name that needs a second line", left: 432.5, right: 428.1, noise: 1,
            label: "A long name that needs a second line, left 432.5 hertz, right 428.1 hertz, pink noise 100 percent, 4.4 hertz beat"
        ),
        SavedFavorite(
            name: "Reading", left: 100, right: 104, noise: 0,
            label: "Reading, left 100 hertz, right 104 hertz, noise 0 percent, 4 hertz beat"
        ),
    ]

    /// Three different beats, three equal ones, and the longest there can be.
    static let layered = [
        SavedFavorite(
            name: "Three speeds", left: 200, right: 206, noise: 0.5, noiseType: 3, extraPairs: [(300, 310), (500, 503)],
            label: "Three speeds, left 200 hertz, right 206 hertz, second pair left 300 hertz, right 310 hertz, "
                + "third pair left 500 hertz, right 503 hertz, ocean swells 50 percent, 6 hertz, 10 hertz, and 3 hertz beats"
        ),
        SavedFavorite(
            name: "One speed", left: 100, right: 104, noise: 1, noiseType: 3, extraPairs: [(300, 304), (500, 504)],
            label: "One speed, left 100 hertz, right 104 hertz, second pair left 300 hertz, right 304 hertz, "
                + "third pair left 500 hertz, right 504 hertz, ocean swells 100 percent, 4 hertz beat"
        ),
        SavedFavorite(
            name: "Longest", left: 999.5, right: 40, noise: 1, noiseType: 3, extraPairs: [(998.5, 40), (997.5, 40)],
            label: "Longest, left 999.5 hertz, right 40 hertz, second pair left 998.5 hertz, right 40 hertz, "
                + "third pair left 997.5 hertz, right 40 hertz, ocean swells 100 percent, "
                + "959.5 hertz, 958.5 hertz, and 957.5 hertz beats"
        ),
    ]

    /// Stored data has to be written as hex in a launch argument, such as "<5b5d>".
    static func launchArgument(for favorites: [SavedFavorite]) throws -> String {
        let entries = favorites.map { favorite -> [String: Any] in
            let sound: [String: Any] = [
                "left": favorite.left, "right": favorite.right, "toneVolume": favorite.volume,
                "noiseLevel": favorite.noise, "noiseType": favorite.noiseType,
                "extraPairs": favorite.extraPairs.map { ["left": $0.0, "right": $0.1] },
            ]
            return ["id": UUID().uuidString, "name": favorite.name, "sound": sound]
        }
        let data = try JSONSerialization.data(withJSONObject: entries)
        return "<\(data.map { String(format: "%02x", $0) }.joined())>"
    }
}

/// The sounds behind the tones, with their stored numbers, in menu order.
private enum Noise: Int, CaseIterable {
    case white = 1, pink = 0, brown = 2, swells = 3, surf = 4

    var name: String {
        switch self {
        case .white: "White noise"
        case .pink: "Pink noise"
        case .brown: "Brown noise"
        case .swells: "Ocean swells"
        case .surf: "Ocean surf"
        }
    }
}

private extension Trait where Self == ConditionTrait {
    static var onlyOnAnIPad: Self {
        .enabled("Only an iPad turns, and has a window this wide") { await UIDevice.current.userInterfaceIdiom == .pad }
    }
}

/// One at a time, because the tests share a single app.
@MainActor
@Suite(.serialized)
struct BinaryStarUITests {
    let app = XCUIApplication()

    /// Runs before every test, and lets XCTest finish with the one before it.
    ///
    /// For 0.2 seconds after each test, XCTest watches for a crash.
    /// It keeps the main thread's run loop going, so the next test starts inside
    /// that wait. Launching there closes the last test's app, which looks like a
    /// crash, and XCTest then waits 20 seconds for a crash report. The tests go on
    /// inside that wait too, and when it gives up, so does everything they're
    /// doing: lookups find nothing, and taps are never sent.
    init() async throws {
        try await Task.sleep(for: .seconds(1))
    }

    /// Launch arguments override saved settings, so every test starts the same.
    private func launch(
        timerMinutes: Int = 0, wake: Bool = false, easesIn: Bool = false,
        startsWithBell: Bool = false, endsWithBell: Bool = false, bellSound: Int = 0,
        toneVolume: Double = 1, noise: Noise = .pink,
        noiseLevel: Double = 0.2, first: (Double, Double) = (200, 206), extraPairs: [(Double, Double)] = [],
        favorites: [SavedFavorite] = [], _ extraArguments: [String] = []
    ) async throws {
        // A frequency that isn't a number counts as never set. Without it, the app
        // would remember the ones from an earlier test.
        let pairArguments = ["second", "third"].enumerated().flatMap { index, name in
            let pair = index < extraPairs.count ? extraPairs[index] : nil
            return ["-\(name)PairIsOn", pair == nil ? "NO" : "YES", "-\(name)PairLeft", pair.map { "\($0.0)" } ?? "none",
                    "-\(name)PairRight", pair.map { "\($0.1)" } ?? "none"]
        }
        app.launchArguments = [
            "-leftFrequency", "\(first.0)", "-rightFrequency", "\(first.1)", "-toneVolume", "\(toneVolume)",
            "-noiseLevel", "\(noiseLevel)", "-noiseType", "\(noise.rawValue)",
            "-timerMinutes", "\(timerMinutes)", "-customTimerMinutes", "0", "-timerEnding", wake ? "1" : "0", "-easesIn", easesIn ? "YES" : "NO",
            "-startsWithBell", startsWithBell ? "YES" : "NO", "-endsWithBell", endsWithBell ? "YES" : "NO", "-bellSound", "\(bellSound)",
            "-savesToHealth", "NO",
            // Already asked, so that iOS's sheet can't appear.
            "-hasRequestedAgeRange", "YES",
            "-favorites", try SavedFavorite.launchArgument(for: favorites),
        ] + pairArguments + extraArguments
        app.launch()
        try #require(await eventually(within: 10) { app.buttons["playButton"].exists })
    }

    /// Waits for something to become true. Unlike the built-in waits, it takes any condition.
    private func eventually(within seconds: Double = 5, _ condition: () -> Bool) async throws -> Bool {
        let deadline = ContinuousClock.now + .seconds(seconds)
        while ContinuousClock.now < deadline {
            if condition() { return true }
            try await Task.sleep(for: .milliseconds(100))
        }
        return condition()
    }

    @Test func rapidTappingEndsInTheRightState() async throws {
        try await launch()
        let button = app.buttons["playButton"]
        #expect(button.label == "Play", "Nothing plays on launch")

        // Fixed coordinates skip the wait for the screen to settle, so the taps are fast.
        let center = app.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: button.frame.midX, dy: button.frame.midY))
        for _ in 0..<7 { center.tap() }
        #expect(try await eventually { button.label == "Pause" }, "An odd number of taps leaves it playing")
        try await Task.sleep(for: .seconds(2))
        #expect(button.label == "Pause", "It keeps playing")

        for _ in 0..<3 { center.tap() }
        #expect(try await eventually { button.label == "Play" }, "It ends paused")
        try await Task.sleep(for: .seconds(2))
        #expect(button.label == "Play")
        #expect(app.state == .runningForeground)
    }

    @Test func changingFrequenciesUpdatesTheReadouts() async throws {
        try await launch()
        let beat = app.descendants(matching: .any)["Beat"].firstMatch
        let left = app.buttons["Left ear readout"]
        let slider = app.sliders["Left ear slider"]
        #expect(beat.label == "6 hertz beat, Theta · Deep meditation")
        #expect(slider.value as? String == "200 hertz", "VoiceOver speaks the frequency")

        app.buttons["Right ear plus"].tap()
        #expect(try await eventually { beat.label == "6.5 hertz beat, Theta · Deep meditation" })

        app.buttons["Right ear minus"].press(forDuration: 2)
        #expect(beat.label != "6 hertz beat, Theta · Deep meditation", "Holding the button repeats")

        try await type("432.5", into: left)
        #expect(try await eventually { left.label == "Left ear, 432.5 hertz" })
        try await type("5000", into: left)
        #expect(try await eventually { left.label == "Left ear, 1,000 hertz" })

        // Drags past the end, as a finger would. The built-in slider adjustment
        // can stop just short of it.
        slider.coordinate(withNormalizedOffset: CGVector(dx: 0.96, dy: 0.5))
            .press(forDuration: 0.1, thenDragTo: slider.coordinate(withNormalizedOffset: CGVector(dx: -0.05, dy: 0.5)))
        #expect(try await eventually { left.label == "Left ear, 40 hertz" })
        #expect(slider.value as? String == "40 hertz")
    }

    @Test func timerCountsDownPausesAndResets() async throws {
        try await launch()
        let timeLeft = app.staticTexts["Time left"]
        let reset = app.buttons["Reset timer"]
        #expect(!explanation.exists, "Nothing to explain while the timer is off")

        try await openTimerSheet()
        tenMinutes.tap()
        try #require(await eventually { app.buttons["Wake"].isEnabled })
        app.buttons["Wake"].tap()
        try await closeSheet()
        #expect(!timeLeft.exists && explanation.label == "Speeds up to 16 Hz over the last 3 minutes, then fades out.")

        app.buttons["playButton"].tap()
        #expect(try await eventually(within: 10) { timeLeft.exists && timeLeft.label.hasPrefix("9 minutes, 5") })
        #expect(!reset.exists)

        app.buttons["playButton"].tap()
        try #require(await eventually { reset.exists })
        let paused = timeLeft.label
        try await Task.sleep(for: .seconds(2))
        #expect(timeLeft.label == paused)
        reset.tap()
        #expect(try await eventually { !timeLeft.exists && !reset.exists })
    }

    /// Checks the fullest version of the screen at the default text size, whose
    /// text takes three lines.
    @Test(arguments: [false, true])
    func everythingFitsWithoutScrolling(everythingOn: Bool) async throws {
        try await launch(timerMinutes: 10, wake: true, easesIn: everythingOn, startsWithBell: everythingOn, endsWithBell: everythingOn)
        // The iPhone SE is too short for this, so there it only has to scroll far enough.
        if app.frame.height <= 667 {
            #expect(try await scrollsClearOfPlayButton(explanation))
            #expect(try await scrollsClearOfPlayButton(app.staticTexts["Use headphones to hear the beat."]))
        } else {
            try await expectNoScrolling()
        }
    }

    @Test func timerOffFitsWithoutScrolling() async throws {
        try await launch()
        try await expectNoScrolling()
    }

    /// Hiding the waves' labels makes room for them. If the layout changed its mind
    /// about that, everything below them would keep moving.
    @Test(arguments: [(0, false), (0, true), (10, false), (10, true)])
    func nothingMovesByItself(minutes: Int, playing: Bool) async throws {
        try await launch(timerMinutes: minutes, wake: true)
        if playing {
            app.buttons["playButton"].tap()
            try #require(await eventually { app.buttons["playButton"].label == "Pause" })
        }
        if minutes > 0, playing {
            // "9:59 left" is narrower than "10:00 left".
            let timeLeft = app.staticTexts["Time left"]
            try #require(await eventually(within: 10) { timeLeft.exists && timeLeft.label.hasPrefix("9 minutes") })
        }
        try await waitUntilStill(app.sliders["Tone slider"])
        func screen() throws -> [(name: String, frame: CGRect)] {
            try everyElement().map { ("\($0.identifier) \($0.label)", $0.frame) }
        }
        let before = try screen()
        #expect(before.count > 20)
        var moved = Set<String>()
        var count = 0
        let deadline = ContinuousClock.now + .seconds(2)
        while ContinuousClock.now < deadline {
            let now = try screen()
            if now.count != before.count { moved.insert("\(now.count) elements instead of \(before.count)") }
            for (new, old) in zip(now, before) {
                let changes = [new.frame.minX - old.frame.minX, new.frame.minY - old.frame.minY,
                               new.frame.width - old.frame.width, new.frame.height - old.frame.height]
                if changes.contains(where: { abs($0) > 0.01 }) { moved.insert("\(old.name) \(old.frame) became \(new.frame)") }
            }
            count += 1
        }
        #expect(moved.isEmpty, "\(moved.sorted().joined(separator: "\n"))")
        #expect(count > 3)
    }

    @Test func largestTextSizeScrollsToEverything() async throws {
        try await launch(timerMinutes: 10, [
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
        ])
        let play = app.buttons["playButton"]
        #expect(play.isHittable && settingsButton.isHittable, "Play and Settings stay in reach")
        #expect(settingsButton.frame.minX > play.frame.maxX && settingsButton.frame.maxX <= app.frame.maxX)
        #expect(abs(settingsButton.frame.midY - play.frame.midY) < 0.6 && settingsButton.frame.height <= play.frame.height + 16)
        #expect(play.frame.width < (Self.isPad ? 85 : 73) && abs(play.frame.midX - app.frame.midX) < 0.6, "Play is where it always is")
        #expect(!explanation.isHittable)
        // Waits after each swipe, so the next one doesn't come before the screen has moved.
        var isReachable = false
        for _ in 0..<6 where !isReachable {
            app.swipeUp()
            isReachable = try await eventually(within: 2) { explanation.isHittable }
        }
        #expect(isReachable)
    }

    @Test(arguments: [false, true], [Noise.pink, .swells])
    private func passesTheAccessibilityAudit(paused: Bool, noise: Noise) async throws {
        let problems = try await timerProblems(minutes: 10, paused: paused, noise: noise)
        #expect(problems.isEmpty, "\(problems.map(\.description).joined(separator: "\n"))")
    }

    /// The audit accepts targets smaller than 44 points, so this checks the size itself.
    @Test func resetIsEasyToTap() async throws {
        try await launch(timerMinutes: 10)
        try await pauseTimer()
        let reset = app.buttons["Reset timer"].frame
        #expect(reset.width >= 44 && reset.height >= 44)
        for neighbor in [app.sliders["Noise slider"], timerButton] {
            #expect(!reset.intersects(neighbor.frame), "Reset doesn't cover \(neighbor)")
        }
        // It's inside the row that opens the sheet. This is its top left corner.
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: reset.minX + 2, dy: reset.minY + 2)).tap()
        #expect(try await eventually { !app.buttons["Reset timer"].exists })
        try await Task.sleep(for: .seconds(1))
        #expect(!app.navigationBars["Timer"].exists, "Only the rest of the row opens the sheet")
    }

    /// At the largest text size, the paused timer doesn't fit on one line.
    /// Each piece should move to its own line instead of wrapping.
    @Test(arguments: [10, 60])
    func largestTextSizeKeepsTimerTextWhole(minutes: Int) async throws {
        try await launch(timerMinutes: minutes, [
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
        ])
        try await pauseTimer()
        let reset = app.buttons["Reset timer"].frame
        #expect(reset.width > reset.height, "A single word is wider than it is tall, unless it's broken")
        for text in [app.staticTexts["Timer"], app.staticTexts["Time left"]] {
            #expect(abs(text.frame.height - reset.height) < 1, "\(text) is one line tall, like Reset")
        }
    }

    /// The button speaks the length as part of its label.
    @Test(arguments: [(0, "Timer, Off"), (10, "Timer, 10 minutes")])
    func timerRowIsExposedToAccessibility(minutes: Int, label: String) async throws {
        try await launch(timerMinutes: minutes)
        let text = app.staticTexts["Timer"]
        try #require(text.exists && timerButton.exists)
        #expect(text.label == "Timer")
        #expect(timerButton.label == label)
        #expect(timerButton.isEnabled && timerButton.isHittable)
    }

    // MARK: - Timer sheet

    private var timerButton: XCUIElement { app.buttons["Timer length"] }
    private var explanation: XCUIElement { app.staticTexts["Timer explanation"] }
    // Only the sheet has these.
    private var offChoice: XCUIElement { app.buttons["Off"] }
    private var tenMinutes: XCUIElement { lengthChoice(10) }
    private var easeInSwitch: XCUIElement { app.switches["Ease in"] }
    private var startBellSwitch: XCUIElement { app.switches["Start bell"] }
    private var endBellSwitch: XCUIElement { app.switches["End bell"] }
    private var bellSoundMenu: XCUIElement { app.buttons["Bell sound"] }
    private var healthSwitch: XCUIElement { app.switches["Save to Apple Health"] }

    private func lengthChoice(_ minutes: Int) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label == '\(minutes) minutes'")).firstMatch
    }

    /// Opens the sheet, by tapping the button or in some other way, and waits for it to stop moving.
    private func openTimerSheet(byTapping tap: (() -> Void)? = nil) async throws {
        try #require(await eventually { timerButton.isHittable })
        if let tap { tap() } else { timerButton.tap() }
        let bar = app.navigationBars["Timer"]
        try #require(await eventually { bar.exists })
        try await waitUntilStill(bar)
    }

    /// Scrolls the sheet until all of something shows, below the title.
    ///
    /// Looks up as little as possible, because on iOS 18, many lookups in a row
    /// make XCTest's own logging crash the app.
    private func reveal(_ item: XCUIElement) async throws {
        let bar = app.navigationBars.firstMatch.frame
        let area = sheetArea
        let bottom = area.maxY
        for _ in 0..<16 {
            let frame = item.exists ? item.frame : .null
            if frame.minY >= bar.maxY - 1, frame.maxY <= bottom, item.isHittable { return }
            // Along the edge, where there are no controls to move by accident.
            let isAbove = frame.minY < bar.maxY
            func point(_ y: Double) -> XCUICoordinate { self.point(0.01, y, in: area) }
            // Held at the end, so that it stops there.
            point(isAbove ? 0.4 : 0.8).press(
                forDuration: 0.05, thenDragTo: point(isAbove ? 0.75 : 0.45), withVelocity: .default, thenHoldForDuration: 0.2
            )
            try await Task.sleep(for: .milliseconds(400))
        }
        Issue.record("\(item) is out of reach")
    }

    @Test func choosingLengthsAndTheEaseIn() async throws {
        try await launch()
        try await openTimerSheet()
        #expect(offChoice.isSelected && !tenMinutes.isSelected)
        #expect(app.staticTexts["Plays until you pause. Choose a length to use the options below."].exists)
        #expect(easeInSwitch.label == "Ease in from 12 Hz")
        #expect(!easeInSwitch.isEnabled && easeInSwitch.value as? String == "0")
        keepScreenshot("Timer sheet, off")
        let lengths = [offChoice] + [10, 20, 30, 45, 60].map(lengthChoice) + [customChoice]
        #expect(lengths.allSatisfy { $0.frame.height >= 43.9 && $0.frame.width >= 44 })
        #expect(Set(lengths.map { $0.frame.minX.rounded() }).count == 4, "Four across")

        // A tap in the row presses only one of the buttons in it.
        tenMinutes.tap()
        #expect(try await eventually { tenMinutes.isSelected })
        #expect(lengths.filter(\.isSelected).count == 1 && !lengthAlert.exists)
        #expect(app.staticTexts["Fades to silence over the last 2 minutes."].exists)
        #expect(easeInSwitch.isEnabled && easeInSwitch.value as? String == "0")
        try await flip(easeInSwitch)
        #expect(app.staticTexts["The beat eases in over the first 2.5 minutes."].exists)
        let wake = app.buttons["Wake"]
        try await reveal(wake)
        wake.tap()
        #expect(try await eventually { wake.isSelected })
        #expect(app.staticTexts["Speeds up the beat to 16 Hz over the last 3 minutes, then fades out."].exists)
        try await closeSheet()
        #expect(timerButton.label == "Timer, 10 minutes")
        #expect(explanation.label
            == "Eases in from 12 Hz over 2.5 minutes. Speeds up to 16 Hz over the last 3 minutes, then fades out.")

        // With the timer off, it's dimmed but stays on.
        try await openTimerSheet()
        offChoice.tap()
        #expect(try await eventually { !easeInSwitch.isEnabled })
        #expect(easeInSwitch.value as? String == "1" && offChoice.isSelected)
        try await reveal(wake)
        app.buttons["Sleep"].tap()
        try await Task.sleep(for: .milliseconds(500))
        #expect(wake.isSelected, "A tap does nothing")
        try await closeSheet()
        #expect(timerButton.label == "Timer, Off" && !explanation.exists)
        #expect(app.buttons["playButton"].label == "Play", "Nothing starts playing")
    }

    @Test func choosingBells() async throws {
        let bells: [XCUIElement] = [startBellSwitch, endBellSwitch, bellSoundMenu]
        try await launch()
        try await openTimerSheet()
        for bell in bells {
            try await reveal(bell)
            #expect(!bell.isEnabled, "Dimmed without a timer")
        }
        #expect(endBellSwitch.label == "End bell" && bellSoundMenu.label.hasPrefix("Bell sound"))
        try await reveal(tenMinutes)
        tenMinutes.tap()
        try #require(await eventually { startBellSwitch.isEnabled })
        try await reveal(bellSoundMenu)
        #expect(!bellSoundMenu.isEnabled, "Dimmed without a bell")

        // Either bell is enough.
        try await reveal(endBellSwitch)
        try await flip(endBellSwitch)
        try await reveal(bellSoundMenu)
        #expect(bellSoundMenu.isEnabled)
        try await reveal(endBellSwitch)
        try await flip(endBellSwitch)
        try await reveal(startBellSwitch)
        try await flip(startBellSwitch)
        try await reveal(bellSoundMenu)
        #expect(bellSoundMenu.isEnabled)

        let chime = app.buttons["Chime"]
        bellSoundMenu.tap()
        try #require(await eventually { chime.exists && chime.isHittable })
        try await waitUntilStill(chime)
        #expect(["Singing bowl", "Temple bell", "Chime"].filter { app.buttons[$0].isSelected } == ["Singing bowl"])
        chime.tap()
        #expect(try await eventually { "\(bellSoundMenu.label) \(bellSoundMenu.value ?? "")".contains("Chime") })
        try await Task.sleep(for: .milliseconds(500))
        try await reveal(endBellSwitch)
        try await flip(endBellSwitch)
        keepScreenshot("Timer sheet, bells on")
        try await closeSheet()
        #expect(explanation.label == "Starts with a bell. Fades to silence over the last 2 minutes, then a bell.")
        #expect(app.buttons["playButton"].label == "Play", "Nothing starts playing")
    }

    /// The sound goes on, and only a new length restarts the countdown.
    @Test func changesWhilePlayingApplyAtOnce() async throws {
        try await launch(timerMinutes: 10)
        app.buttons["playButton"].tap()
        let timeLeft = app.staticTexts["Time left"]
        try #require(await eventually(within: 15) { timeLeft.exists && timeLeft.label.hasPrefix("9 minutes, 5") })
        try await openTimerSheet()
        for name in ["Wake", "Sleep", "Wake"] {
            try await reveal(app.buttons[name])
            app.buttons[name].tap()
            try #require(await eventually { app.buttons[name].isSelected })
        }
        try await closeSheet()
        #expect(timeLeft.label.hasPrefix("9 minutes") && app.buttons["playButton"].label == "Pause")
        try await openTimerSheet()
        lengthChoice(20).tap()
        try await closeSheet()
        #expect(try await eventually { timeLeft.label.hasPrefix("19 minutes, 5") })
        #expect(app.buttons["playButton"].label == "Pause", "It never stopped")
    }

    /// Only looks at it, because a tap would ask for permission to use the real Health app.
    @Test func bothSheetsHaveTheHealthSwitch() async throws {
        try await launch()
        let footer = app.staticTexts[
            "Saves your listening as Mindful Minutes, with or without a timer. Anything under a minute is skipped."
        ]
        func checkSwitch() async throws {
            try await reveal(healthSwitch)
            #expect(healthSwitch.label == "Save to Apple Health")
            #expect(healthSwitch.isEnabled && healthSwitch.value as? String == "0", "It isn't dimmed without a timer")
            try await reveal(footer)
        }
        try await openTimerSheet()
        try await checkSwitch()
        try await closeSheet()
        try await openSettings()
        try await checkSwitch()
    }

    /// All of the row opens the sheet, 44 points tall, as wide as the sliders.
    @Test func theWholeTimerRowOpensTheSheet() async throws {
        try await launch()
        let button = timerButton.frame, title = app.staticTexts["Timer"].frame, noise = app.sliders["Noise slider"].frame
        #expect(button.height >= 43.9 && button.width >= 43.9 && button.minY >= noise.maxY - 0.1)
        for point in [CGPoint(x: button.maxX - 1, y: button.minY + 1), CGPoint(x: button.minX + 1, y: button.maxY - 1),
                      CGPoint(x: title.midX, y: title.midY), CGPoint(x: app.frame.midX, y: button.minY + 1),
                      CGPoint(x: app.frame.midX, y: button.maxY - 1)] {
            try await openTimerSheet {
                app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: point.x, dy: point.y)).tap()
            }
            try await closeSheet()
        }
    }

    /// Leaves out the check that text can grow, as `layersPassTheAccessibilityAudit` does.
    /// `largestTextSizeReachesEverythingInTheTimerSheet` covers that.
    @Test(arguments: [0, 20])
    func theTimerSheetPassesTheAccessibilityAudit(minutes: Int) async throws {
        try await launch(timerMinutes: minutes, easesIn: true, startsWithBell: true, endsWithBell: true)
        try await openTimerSheet()
        try expectNoSheetProblems()
        // On iOS 18, the title bar lets rows show through, and the audit takes them
        // for problems. `settingsPassTheAccessibilityAudit` has the same last rows.
        guard #available(iOS 26, *) else { return }
        try await reveal(healthSwitch)
        try expectNoSheetProblems()
    }

    @Test func largestTextSizeReachesEverythingInTheTimerSheet() async throws {
        try await launch(timerMinutes: 480, easesIn: true, startsWithBell: true, endsWithBell: true, Self.largestTextSize)
        for _ in 0..<3 where try await !scrollsClearOfPlayButton(timerButton) {}
        try await openTimerSheet()
        keepScreenshot("Timer sheet, largest text")
        let lengths = [offChoice] + [10, 20, 30, 45, 60, 480].map(lengthChoice) + [customChoice]
        var heights: [CGFloat] = []
        for length in lengths {
            try await reveal(length)
            heights.append(length.frame.height)
        }
        #expect(Set(heights.map { $0.rounded() }).count == 1 && heights[0] < 90, "One line each: \(heights)")
        for item in [easeInSwitch, startBellSwitch, app.buttons["Timer ending"], endBellSwitch, bellSoundMenu, healthSwitch] {
            try await reveal(item)
            #expect(item.frame.minX >= 0 && item.frame.maxX <= app.frame.maxX && item.frame.height > 60, "\(item)")
            keepScreenshot("Timer sheet, largest text, \(item.identifier)")
        }
    }

    // MARK: - Settings

    private var settingsButton: XCUIElement { app.buttons["settingsButton"] }

    private func openSettings() async throws {
        settingsButton.tap()
        let bar = app.navigationBars["Settings"]
        try #require(await eventually { bar.exists })
        try await waitUntilStill(bar)
    }

    @Test func theGearOpensSettings() async throws {
        try await launch()
        let gear = settingsButton.frame, play = app.buttons["playButton"].frame
        #expect(settingsButton.label == "Settings")
        #expect(gear.width >= 43.9 && gear.height >= 43.9)
        #expect(abs(gear.midX - star.frame.midX) < 0.6 && abs(gear.midY - play.midY) < 0.6)
        try await openSettings()
        #expect(app.descendants(matching: .any).matching(NSPredicate(format: "label MATCHES 'Version, [0-9.]+'")).firstMatch.exists)
        keepScreenshot("Settings")
        try await closeSheet()
    }

    /// `largestTextSizeFitsInSettings` covers the text size.
    @Test func settingsPassTheAccessibilityAudit() async throws {
        try await launch()
        try await openSettings()
        try expectNoSheetProblems(hasShortcutsButton: true)
    }

    @Test func largestTextSizeFitsInSettings() async throws {
        let version = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Version, '")).firstMatch
        var heights: [[CGFloat]] = []
        for arguments in [[], Self.largestTextSize] {
            try await launch(arguments)
            try await openSettings()
            try await reveal(healthSwitch)
            let height = healthSwitch.frame.height
            try await reveal(version)
            heights.append([height, version.frame.height])
        }
        keepScreenshot("Settings, largest text")
        #expect(heights[1][0] > 1.8 * heights[0][0] && heights[1][1] > 1.3 * heights[0][1], "\(heights)")
    }

    /// Apple's button, which opens the Shortcuts app. Doesn't tap it, to stay in this app.
    @Test func theShortcutsButtonIsEasyToReach() async throws {
        for arguments in [[], Self.largestTextSize] {
            try await launch(arguments)
            try await openSettings()
            let button = app.buttons.matching(NSPredicate(format: "label == 'Binary Star shortcuts'")).firstMatch
            try await reveal(button)
            #expect(button.frame.height >= 43.9 && button.frame.width >= 43.9, "\(button.frame)")
            #expect(button.frame.minX >= 0 && button.frame.maxX <= app.frame.maxX)
        }
        keepScreenshot("Shortcuts button, largest text")
    }

    /// Doesn't tap Privacy Policy, because that would open Safari and need the web.
    @Test func theLinksAreEasyToReach() async throws {
        for arguments in [[], Self.largestTextSize] {
            try await launch(arguments)
            try await openSettings()
            for name in ["Email Support", "Privacy Policy"] {
                let link = app.links[name]
                try await reveal(link)
                #expect(link.isHittable && link.label == name)
                #expect(link.frame.height >= 43.9 && link.frame.width > 0.7 * sheetArea.width, "\(link.frame)")
                #expect(link.frame.minX >= 0 && link.frame.maxX <= app.frame.maxX)
            }
        }
        keepScreenshot("Links, largest text")
    }

    /// The simulator has no email app, so this always shows the alert.
    @Test func emailSupportSaysWhenThereIsNoEmailApp() async throws {
        try await launch()
        try await openSettings()
        let link = app.links["Email Support"]
        let alert = app.alerts["Can’t open an email app"]
        try await reveal(link)
        for button in ["OK", "Copy Address"] {
            link.tap()
            try #require(await eventually { alert.exists })
            #expect(alert.staticTexts["You can write to mrlonis.apps@gmail.com from any email app."].exists)
            #expect(alert.buttons.count == 2)
            alert.buttons[button].tap()
            #expect(try await eventually { !alert.exists })
        }
        #expect(app.navigationBars["Settings"].exists, "The sheet stays open")
    }

    /// Leaves out the check that text can grow. It enlarges the text and then
    /// reports the rows that this pushes off the screen.
    ///
    /// - Parameter hasShortcutsButton: Leaves out one report that text may be clipped. It's
    ///   about the text inside Apple's own button, and goes away with the button.
    private func expectNoSheetProblems(hasShortcutsButton: Bool = false) throws {
        var issues = try auditIssues()
        if hasShortcutsButton,
           let index = issues.firstIndex(where: {
               // On an iPad, the audit can name it.
               $0.auditType == .textClipped && ($0.element == nil || Self.isPad && $0.element?.label == "Binary Star shortcuts")
           }) {
            issues.remove(at: index)
        }
        let problems = issues
            .filter { !isFalseAlarm($0) && $0.auditType != .dynamicType }
            // On iOS 18, the audit misreads a row that the edge of the screen cuts
            // in two, and can't name it. Without any one of the sections, so that
            // nothing is cut, it finds nothing. Later versions get all of it right.
            .filter { issue in
                if #available(iOS 26, *) { return true }
                return issue.element != nil || ![.elementDetection, .textClipped].contains(issue.auditType)
            }
            .map { "\($0.detailedDescription) [\($0.element.map { "\($0) \($0.frame)" } ?? "no element")]" }
        #expect(problems.isEmpty, "\(problems.joined(separator: "\n"))")
    }

    // MARK: - Ease-in

    @Test func aSessionEasesInFromTwelveHertz() async throws {
        try await launch(timerMinutes: 10, easesIn: true)
        let left = app.buttons["Left ear readout"], right = app.buttons["Right ear readout"]
        let waves = app.images["Left ear, right ear, and combined waves"]
        #expect(beat.label == "6 hertz beat, Theta · Deep meditation", "The chosen beat, before it starts")
        app.buttons["playButton"].tap()
        #expect(try await eventually { beat.label.hasPrefix("12 hertz beat") })
        #expect(waves.value as? String == "12 swells in one second")
        #expect(left.label == "Left ear, 200 hertz" && right.label == "Right ear, 206 hertz")
        let timeLeft = app.staticTexts["Time left"]
        try #require(await eventually(within: 10) { timeLeft.exists && timeLeft.label.contains(" minutes, 5") })
        #expect(["11.9 hertz beat", "12 hertz beat"].contains { beat.label.hasPrefix($0) })
        keepScreenshot("Easing in")

        app.buttons["playButton"].tap()
        let reset = app.buttons["Reset timer"]
        try #require(await eventually { reset.exists })
        try await Task.sleep(for: .seconds(1))
        #expect(["11.9 hertz beat", "12 hertz beat"].contains { beat.label.hasPrefix($0) }, "It holds while paused")
        reset.tap()
        #expect(try await eventually { beat.label == "6 hertz beat, Theta · Deep meditation" })
        #expect(waves.value as? String == "6 swells in one second")
        #expect(left.label == "Left ear, 200 hertz" && right.label == "Right ear, 206 hertz")
    }

    /// Compares the whole screen with the switch off and on.
    ///
    /// The ease-in's text takes a second line, and the waves give up its height.
    /// So the screen without an ease-in has a start bell, whose text with Wake takes
    /// two lines too, and then everything should be in exactly the same place.
    @Test(arguments: [(0, false), (10, true), (60, true), (10, false)])
    func theEaseInMovesNothingOnTheMainScreen(minutes: Int, wake: Bool) async throws {
        func screen(wake: Bool, easesIn: Bool, startsWithBell: Bool = false) async throws -> [(name: String, frame: CGRect)] {
            try await launch(timerMinutes: minutes, wake: wake, easesIn: easesIn, startsWithBell: startsWithBell)
            // Where space is tight, the rows move closer together just after launch.
            try await waitUntilStill(minutes > 0 ? explanation : timerButton)
            return try everyElement().map { element in
                let isText = element.identifier == "Timer explanation"
                // Its words differ, and so does the width of the longer line.
                let name = isText ? element.identifier : "\(element.elementType.rawValue) \(element.identifier) \(element.label)"
                let frame = isText ? CGRect(origin: element.frame.origin, size: CGSize(width: 0, height: element.frame.height)) : element.frame
                return (name, frame)
            }
        }
        let before = try await screen(wake: minutes > 0, easesIn: false, startsWithBell: minutes > 0)
        let button = timerButton.frame
        // "Off" is so short that its button reaches past its text on both sides.
        if minutes > 0 {
            let end = Self.isPad ? app.sliders["Left ear slider"].frame.maxX : app.frame.maxX - 24
            #expect(abs(end - button.maxX) < 0.01, "In line with the ends of the sliders")
        }
        let after = try await screen(wake: wake, easesIn: true)
        keepScreenshot("Ease-in, \(minutes) minutes, \(wake ? "Wake" : "Sleep")")
        #expect(timerButton.frame == button)
        #expect(after.map(\.name) == before.map(\.name))
        for name in ["layersButton", "favoritesButton", "Beat", "Left ear slider", "Noise slider", "Timer length", "playButton"] {
            #expect(after.contains { $0.name.contains(name) }, "\(name) is among them")
        }
        for (new, old) in zip(after, before) {
            // Far less than a pixel, because the frames come with rounding errors.
            let isSame = [(new.frame.minX, old.frame.minX), (new.frame.minY, old.frame.minY),
                          (new.frame.width, old.frame.width), (new.frame.height, old.frame.height)]
                .allSatisfy { abs($0 - $1) < 0.01 }
            #expect(isSame, "\(old.name) \(old.frame) became \(new.frame)")
        }
    }

    /// The same checks as in `passesTheAccessibilityAudit`.
    @Test(arguments: [false, true], [false, true])
    func anEaseInPassesTheAccessibilityAudit(paused: Bool, wake: Bool) async throws {
        let problems = try await timerProblems(minutes: 10, paused: paused, wake: wake, easesIn: true)
        #expect(problems.isEmpty, "\(problems.map(\.description).joined(separator: "\n"))")
    }

    // MARK: - Custom timer lengths

    private var customChoice: XCUIElement { app.buttons["Custom…"] }
    private var lengthAlert: XCUIElement { app.alerts["Timer length"] }

    /// In the open sheet, chooses Custom…, types, and taps a button.
    private func typeLength(_ text: String, thenTap button: String = "Set", placeholder: String? = nil) async throws {
        customChoice.tap()
        let field = lengthAlert.textFields.firstMatch
        try #require(await eventually { field.exists })
        if let placeholder { #expect(field.placeholderValue == placeholder && ["", placeholder].contains(field.value as? String)) }
        if !text.isEmpty { field.typeText(text) }
        lengthAlert.buttons[button].tap()
        try #require(await eventually { !lengthAlert.exists && customChoice.isHittable })
        // A tap that comes while the alert is still closing does nothing.
        try await Task.sleep(for: .milliseconds(500))
    }

    @Test func aCustomLengthStaysInTheSheet() async throws {
        try await launch()
        try await openTimerSheet()
        customChoice.tap()
        try #require(await eventually { lengthAlert.exists })
        #expect(lengthAlert.staticTexts["From 5 to 480 minutes"].exists)
        #expect(app.keyboards.keys["5"].exists && !app.keyboards.keys["a"].exists, "A number pad")
        lengthAlert.buttons["Cancel"].tap()
        try #require(await eventually { !lengthAlert.exists })
        try await Task.sleep(for: .milliseconds(500))
        #expect(offChoice.isSelected)

        try await typeLength("25", placeholder: "15")
        try #require(await eventually { lengthChoice(25).exists })
        keepScreenshot("Timer sheet, custom length")
        let choices = [offChoice] + [10, 20, 25, 30, 45, 60].map(lengthChoice) + [customChoice]
        #expect(choices.filter(\.isSelected).map(\.label) == ["25 minutes"])
        // From left to right, and then down.
        let places = choices.map { $0.frame.minY.rounded() * 1_000 + $0.frame.minX }
        #expect(places == places.sorted(), "They're in order")

        // It stays after choosing another, until a new one replaces it.
        tenMinutes.tap()
        #expect(try await eventually { tenMinutes.isSelected && lengthChoice(25).exists && !lengthChoice(25).isSelected })
        try await typeLength("3", placeholder: "10")
        #expect(try await eventually { lengthChoice(5).isSelected && !lengthChoice(25).exists }, "The nearest limit")

        // Cancel, and nothing typed.
        try await typeLength("99", thenTap: "Cancel", placeholder: "5")
        try await typeLength("", placeholder: "5")
        #expect(lengthChoice(5).isSelected && !lengthChoice(99).exists)
        // A fixed length is only selected, and the custom one stays.
        try await typeLength("30")
        #expect(try await eventually { lengthChoice(30).isSelected && lengthChoice(5).exists })
        #expect(app.buttons.matching(NSPredicate(format: "label == '30 minutes'")).count == 1)
        try await closeSheet()
        #expect(timerButton.label == "Timer, 30 minutes" && explanation.exists)
    }

    @Test func aNewLengthRestartsTheCountdown() async throws {
        try await launch(timerMinutes: 10)
        try await pauseTimer()
        let reset = app.buttons["Reset timer"], timeLeft = app.staticTexts["Time left"]
        let paused = timeLeft.label
        try await openTimerSheet()
        try await typeLength("10")
        try await closeSheet()
        #expect(reset.exists && timeLeft.label == paused, "The same length changes nothing")
        try await openTimerSheet()
        try await typeLength("12")
        try await closeSheet()
        #expect(try await eventually { timerButton.label == "Timer, 12 minutes" && !reset.exists && !timeLeft.exists })
    }

    @Test func theLongestTimeLeftStaysOnOneLine() async throws {
        try await launch(timerMinutes: 480)
        let oneLine = app.staticTexts["Timer"].frame.height
        try await pauseTimer()
        let timeLeft = app.staticTexts["Time left"]
        #expect(timeLeft.label.hasPrefix("479 minutes, 5"))
        keepScreenshot("Longest timer")
        let row = [app.staticTexts["Timer"], timeLeft, app.buttons["Reset timer"], timerButton].map(\.frame)
        for (left, right) in zip(row, row.dropFirst()) {
            #expect(left.maxX <= right.maxX && abs(left.midY - right.midY) < 1, "Side by side")
        }
        #expect(row[1].maxX < row[2].midX && row[2].midX < row[3].minX)
        #expect(abs(row[1].height - oneLine) < 1)
        #expect(row[3].maxX <= app.frame.maxX)
    }

    // MARK: - Tone volume

    private var toneSlider: XCUIElement { app.sliders["Tone slider"] }

    /// Drags the slider between two parts of its width. Its element also covers the
    /// text above it, so this measures from the bottom.
    private func dragToneSlider(from start: Double, to end: Double) async throws {
        func point(_ x: Double) -> XCUICoordinate {
            toneSlider.coordinate(withNormalizedOffset: CGVector(dx: x, dy: 1)).withOffset(CGVector(dx: 0, dy: -15.5))
        }
        point(start).press(forDuration: 0.1, thenDragTo: point(end))
        // XCTest drops a tap that comes too soon after a drag.
        try await Task.sleep(for: .milliseconds(500))
    }

    @Test func draggingTheToneSliderChangesOnlyTheVolumeAndTheStar() async throws {
        try await launch(favorites: [SavedFavorite.examples[0]])
        /// Everything on the screen, each with the name of the control it belongs to.
        func screen() throws -> [(name: String, state: String)] {
            try everyElement(under: "screen") { parent, element in
                element.identifier.isEmpty || parent == "favoritesButton" ? parent : element.identifier
            }
            .map { ($0.context, "\($0.element.label), \($0.element.value ?? "none"), \($0.element.frame)") }
        }
        #expect(toneSlider.label == "Tone volume" && toneSlider.value as? String == "100%")
        #expect(!app.staticTexts["Tones"].exists && !app.staticTexts["100%"].exists, "VoiceOver gets both from the slider alone")
        #expect(star.value as? String == "This sound is saved as Evening sit")
        let before = try screen()

        try await dragToneSlider(from: 0.95, to: 0.5)
        try #require(await eventually { toneSlider.value as? String != "100%" })
        #expect(star.value as? String == "This sound isn’t saved")
        let after = try screen()
        try #require(after.count == before.count)
        let changed = Set(zip(after, before).filter { $0.state != $1.state }.map(\.0.name))
        #expect(changed == ["Tone slider", "favoritesButton"])

        // Both ends, where it stops.
        try await dragToneSlider(from: 0.5, to: -0.1)
        #expect(try await eventually { toneSlider.value as? String == "10%" })
        try await dragToneSlider(from: 0.04, to: 1.1)
        #expect(try await eventually { toneSlider.value as? String == "100%" })
        #expect(try await eventually { star.value as? String == "This sound is saved as Evening sit" })
        #expect(try screen().map(\.state) == before.map(\.state))
    }

    /// With the longest text there can be on one line, and with several pairs.
    @Test func quietFavoritesComeBack() async throws {
        let quiet = [
            SavedFavorite(
                name: "Barely there", left: 200, right: 206, volume: 0.1, noise: 1, noiseType: 3,
                label: "Barely there, left 200 hertz, right 206 hertz, tones 10 percent, ocean swells 100 percent, 6 hertz beat"
            ),
            SavedFavorite(
                name: "Quiet layers", left: 200, right: 206, volume: 0.6, noise: 0.5, noiseType: 3, extraPairs: Self.differentPairs,
                label: "Quiet layers, left 200 hertz, right 206 hertz, second pair left 300 hertz, right 310 hertz, "
                    + "third pair left 500 hertz, right 503 hertz, tones 60 percent, ocean swells 50 percent, 6 hertz, 10 hertz, and 3 hertz beats"
            ),
        ]
        try await launch(toneVolume: 0.6, favorites: quiet)
        #expect(toneSlider.value as? String == "60%")
        try await openFavorites()
        saveRow.tap()
        try #require(await eventually { app.alerts["Save favorite"].exists })
        #expect(app.alerts.staticTexts["Left 200 · Right 206 · Tones 60% · Pink 20%"].exists)
        try await saveName("Soft")
        #expect(try await eventually { app.staticTexts["This sound is saved, as Soft"].exists })
        keepScreenshot("Quiet favorites")
        for (favorite, volume) in [(quiet[0], "10%"), (quiet[1], "60%")] {
            row(favorite).tap()
            #expect(try await eventually { star.isHittable && star.value as? String == "This sound is saved as \(favorite.name)" })
            #expect(toneSlider.value as? String == volume)
            try await openFavorites()
        }
        app.buttons["Soft, left 200 hertz, right 206 hertz, tones 60 percent, pink noise 20 percent, 6 hertz beat"].tap()
        #expect(try await eventually { star.isHittable && star.value as? String == "This sound is saved as Soft" })
        #expect(toneSlider.value as? String == "60%" && noiseSlider.value as? String == "20%")
    }

    @Test func largestTextSizeReachesTheToneSlider() async throws {
        try await launch(toneVolume: 0.5, Self.largestTextSize)
        #expect(try await swipeUpUntil { toneSlider.exists && toneSlider.isHittable && toneSlider.frame.maxY <= app.buttons["playButton"].frame.minY })
        try await waitUntilStill(toneSlider)
        keepScreenshot("Tone slider, largest text")
        try await dragToneSlider(from: 0.45, to: 1.1)
        #expect(try await eventually { toneSlider.value as? String == "100%" })
    }

    /// On the iPhone SE, which has no room for the waves' labels even with the timer off.
    @Test func theScreenWithoutLabelsPassesTheAccessibilityAudit() async throws {
        try await launch(toneVolume: 0.6)
        let problems = try await auditProblems()
        #expect(problems.isEmpty, "\(problems.map(\.description).joined(separator: "\n"))")
    }

    // MARK: - Noise

    private var noiseMenu: XCUIElement { app.buttons["Noise type"] }
    private var noiseSlider: XCUIElement { app.sliders["Noise slider"] }

    /// Only the open menu has buttons with these labels.
    private func choice(_ noise: Noise) -> XCUIElement { app.buttons[noise.name] }

    /// Opens the menu, by tapping its middle or in some other way, and waits for it to stop moving.
    private func openNoiseMenu(byTapping tap: (() -> Void)? = nil) async throws {
        try #require(await eventually { noiseMenu.isHittable })
        if let tap { tap() } else { noiseMenu.tap() }
        // The first choice, because the menu scrolls at the largest text sizes.
        try #require(await eventually { choice(.white).exists && choice(.white).isHittable })
        try await waitUntilStill(choice(.white))
    }

    private func choose(_ noise: Noise, opening: Bool = true) async throws {
        if opening { try await openNoiseMenu() }
        choice(noise).tap()
        try #require(await eventually { !choice(noise).exists && noiseMenu.isHittable })
        // A tap that comes while the menu is still closing does nothing.
        try await Task.sleep(for: .milliseconds(500))
    }

    @Test func choosingEachNoiseTypeChangesOnlyTheSound() async throws {
        try await launch(favorites: [SavedFavorite.examples[0]])
        try await openNoiseMenu()
        let choices = Noise.allCases.map(choice)
        #expect(choices.allSatisfy { $0.isHittable })
        #expect(choices.map(\.frame.minY) == choices.map(\.frame.minY).sorted(), "They're in order")
        #expect(choices.map(\.isSelected) == Noise.allCases.map { $0 == .pink }, "Only the current one has a checkmark")
        try await choose(.pink, opening: false)

        // The slider's distance from the one above is what it was when this row
        // was plain text: 49 points for the row, plus the space between rows.
        // The iPhone SE and 13 mini use the smaller space with the timer off.
        // An iPad spreads the rows out by as much as there's room for, up to 28.
        let distance = Self.isPad
            ? noiseSlider.frame.maxY - toneSlider.frame.maxY
            : 49.0 + (app.frame.height <= 812 ? 8 : 12)
        #expect((57...77.6).contains(distance))
        let timer = app.buttons["Timer length"].frame
        let playButton = app.buttons["playButton"]
        var playLabel = "Play"
        // Two while paused, and then the rest while playing.
        for noise in [Noise.brown, .surf, .white, .swells, .pink] {
            if noise == .white {
                playButton.tap()
                playLabel = "Pause"
                #expect(try await eventually { playButton.label == playLabel })
            }
            try await choose(noise)
            #expect(try await eventually { noiseMenu.value as? String == noise.name && noiseSlider.label == noise.name })
            #expect(noiseMenu.label == "Noise type")
            #expect(try await eventually { noiseSlider.value as? String == "20%" }, "The slider doesn't move")
            let starValue = noise == .pink ? "This sound is saved as Evening sit" : "This sound isn’t saved"
            #expect(try await eventually { star.value as? String == starValue })
            #expect(try await eventually { playButton.label == playLabel })
            #expect(try await eventually {
                abs(noiseSlider.frame.maxY - toneSlider.frame.maxY - distance) < 0.6
            }, "The row is as tall as it always was")
            #expect(try await eventually { app.buttons["Timer length"].frame == timer }, "Nothing below it moves")
        }
        #expect(!app.staticTexts["20%"].exists, "VoiceOver gets the percentage from the slider alone")
        playButton.tap()
        #expect(try await eventually { playButton.label == "Play" })
    }

    @Test func anOceanFavoriteComesBack() async throws {
        try await launch(noise: .surf)
        try await openFavorites()
        saveRow.tap()
        try #require(await eventually { app.alerts["Save favorite"].exists })
        #expect(app.alerts.staticTexts["Left 200 · Right 206 · Ocean surf 20%"].exists)
        try await saveName("Shore")
        app.buttons["Close"].tap()
        #expect(try await eventually { star.isHittable && star.value as? String == "This sound is saved as Shore" })

        try await choose(.pink)
        #expect(try await eventually { star.value as? String == "This sound isn’t saved" })
        try await openFavorites()
        app.buttons["Shore, left 200 hertz, right 206 hertz, ocean surf 20 percent, 6 hertz beat"].tap()
        #expect(try await eventually { star.isHittable && star.value as? String == "This sound is saved as Shore" })
        #expect(noiseMenu.value as? String == "Ocean surf")
        #expect(noiseSlider.label == "Ocean surf" && noiseSlider.value as? String == "20%")
    }

    /// The menu sits between two sliders that people drag, so it can't have the
    /// usual 44 points of height. Every part of what it does have must work.
    @Test(arguments: [false, true])
    func noiseMenuIsEasyToTapBetweenTheSliders(timerOn: Bool) async throws {
        try await launch(timerMinutes: timerOn ? 10 : 0, wake: timerOn, noiseLevel: 0)
        let menu = noiseMenu.frame
        let above = toneSlider.frame
        let below = noiseSlider.frame
        #expect(menu.width >= 44 && menu.height >= 27.9)
        // In the compact layout, it takes 1 point of each slider's edge. The
        // round part that people hold begins at least 2 points in.
        let isCompact = below.minY - above.maxY < 28
        let overlap = isCompact ? 1.1 : 0.1
        #expect(menu.minY >= above.maxY - overlap)
        #expect(menu.maxY <= below.minY + overlap)

        // Taps at its very top and bottom open it.
        for y in [menu.minY + 0.5, menu.maxY - 0.5] {
            try await openNoiseMenu {
                app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: menu.midX, dy: y)).tap()
            }
            try await choose(.pink, opening: false)
        }
    }

    /// At their far left, both sliders are right beside the menu.
    @Test func slidersStillDragFromBesideTheNoiseMenu() async throws {
        try await launch(toneVolume: 0.1, noiseLevel: 0)

        // Held by the edge that's closest to the menu. The tone slider's element also
        // covers the text above it, so both are measured from that edge.
        for (slider, start, edge, inset) in [(noiseSlider, "0%", 0.0, 4.65), (toneSlider, "10%", 1, -4.65)] {
            #expect(slider.value as? String == start)
            func point(_ x: Double) -> XCUICoordinate {
                slider.coordinate(withNormalizedOffset: CGVector(dx: x, dy: edge)).withOffset(CGVector(dx: 0, dy: inset))
            }
            point(0.04).press(forDuration: 0.1, thenDragTo: point(0.6))
            #expect(try await eventually { slider.value as? String != start }, "\(slider) moved")
            #expect(!choice(.surf).exists, "The menu stayed closed")
        }
        #expect(try await eventually { noiseMenu.value as? String == "Pink noise" })
    }

    @Test func largestTextSizeKeepsTheNoiseNameWhole() async throws {
        try await launch(noise: .swells, noiseLevel: 1, [
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
        ])
        #expect(try await swipeUpUntil { noiseMenu.exists && noiseMenu.isHittable && noiseSlider.isHittable })
        #expect(noiseMenu.value as? String == "Ocean swells" && noiseSlider.value as? String == "100%")
        #expect(noiseMenu.frame.minX >= 0 && noiseMenu.frame.maxX <= app.frame.maxX)
        // One line for each word at most, or else a word is broken.
        #expect(noiseMenu.frame.height < 2.2 * app.staticTexts["Timer"].frame.height)

        // The open menu is taller than the screen, so the last choice needs a scroll.
        try await openNoiseMenu()
        choice(.pink).swipeUp()
        try #require(await eventually { choice(.surf).exists && choice(.surf).isHittable })
        try await waitUntilStill(choice(.surf))
        try await choose(.surf, opening: false)
        #expect(try await eventually { noiseMenu.value as? String == "Ocean surf" })
    }

    /// Waits after each swipe, as `largestTextSizeScrollsToEverything` does.
    private func swipeUpUntil(_ condition: () -> Bool) async throws -> Bool {
        for _ in 0..<8 {
            if try await eventually(within: 1, condition) { return true }
            app.swipeUp(velocity: .slow)
        }
        return try await eventually(within: 1, condition)
    }

    // MARK: - Favorites

    private var star: XCUIElement { app.buttons["favoritesButton"] }
    private var saveRow: XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Save this sound'")).firstMatch
    }

    private func openFavorites() async throws {
        star.tap()
        let bar = app.navigationBars["Favorites"]
        try #require(await eventually { bar.exists })
        try await waitUntilStill(bar)
    }

    /// A tap doesn't land on a sheet that's still opening, or a list that's still scrolling.
    private func waitUntilStill(_ element: XCUIElement) async throws {
        var last = CGRect.null
        try #require(await eventually {
            defer { last = element.exists ? element.frame : .null }
            return element.exists && element.frame == last
        })
    }

    /// Types into the name alert, or accepts what's there, and then saves.
    private func saveName(_ name: String? = nil) async throws {
        let field = app.alerts.textFields.firstMatch
        try #require(await eventually { field.exists })
        if let name { field.typeText(name) }
        app.alerts.buttons["Save"].tap()
        try #require(await eventually { !app.alerts.firstMatch.exists })
    }

    private func swipe(_ label: String, thenTap action: String) async throws {
        app.buttons[label].swipeLeft()
        let button = app.buttons[action]
        try #require(await eventually { button.isHittable })
        button.tap()
    }

    @Test func savingAndUsingAFavorite() async throws {
        try await launch()
        #expect(star.label == "Favorites")
        #expect(star.value as? String == "This sound isn’t saved")
        try await openFavorites()
        #expect(app.staticTexts["No favorites yet"].exists)
        #expect(!app.buttons["Edit"].exists, "There's nothing to edit")

        saveRow.tap()
        try #require(await eventually { app.alerts["Save favorite"].exists })
        #expect(app.alerts.staticTexts["Left 200 · Right 206 · Pink 20%"].exists)
        #expect(app.alerts.textFields.firstMatch.value as? String == "6 Hz beat")
        try await saveName()

        // The list stays open.
        let favorite = app.buttons["6 Hz beat, left 200 hertz, right 206 hertz, pink noise 20 percent, 6 hertz beat"]
        #expect(try await eventually { favorite.exists && favorite.isSelected })
        #expect(app.staticTexts["This sound is saved, as 6 Hz beat"].exists)
        #expect(!saveRow.exists, "The same settings can't be saved twice")
        #expect(app.buttons["Edit"].exists && !app.staticTexts["No favorites yet"].exists)
        app.buttons["Close"].tap()
        #expect(try await eventually { star.isHittable && star.value as? String == "This sound is saved as 6 Hz beat" })

        for slider in [app.sliders["Left ear slider"], app.sliders["Noise slider"]] {
            slider.coordinate(withNormalizedOffset: CGVector(dx: slider.identifier == "Noise slider" ? 0.2 : 0.5, dy: 0.5))
                .press(forDuration: 0.1, thenDragTo: slider.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)))
        }
        // XCTest drops a tap that comes too soon after a drag.
        try await Task.sleep(for: .milliseconds(500))
        #expect(try await eventually { star.value as? String == "This sound isn’t saved" })
        #expect(app.buttons["Left ear readout"].label != "Left ear, 200 hertz")
        #expect(app.sliders["Noise slider"].value as? String != "20%")

        try await openFavorites()
        #expect(!favorite.isSelected)
        favorite.tap()
        #expect(try await eventually { star.isHittable }, "The list closes")
        #expect(star.value as? String == "This sound is saved as 6 Hz beat")
        #expect(app.buttons["Left ear readout"].label == "Left ear, 200 hertz")
        #expect(app.buttons["Right ear readout"].label == "Right ear, 206 hertz")
        #expect(app.sliders["Noise slider"].value as? String == "20%")
        #expect(app.buttons["playButton"].label == "Play", "Nothing starts playing")
    }

    @Test func typedNamesReplaceTheSuggestion() async throws {
        try await launch()
        try await openFavorites()
        saveRow.tap()
        try await saveName("Morning")
        #expect(try await eventually { app.staticTexts["This sound is saved, as Morning"].exists })

        try await swipe("Morning, left 200 hertz, right 206 hertz, pink noise 20 percent, 6 hertz beat", thenTap: "Rename")
        try #require(await eventually { app.alerts["Rename favorite"].exists })
        #expect(app.alerts.textFields.firstMatch.value as? String == "Morning")
        try await saveName("Night")
        #expect(try await eventually { app.staticTexts["This sound is saved, as Night"].exists })
    }

    @Test func deletingFavorites() async throws {
        let labels = SavedFavorite.examples.map(\.label)
        try await launch(favorites: SavedFavorite.examples)
        #expect(star.value as? String == "This sound is saved as Evening sit")
        try await openFavorites()

        // By swiping. The matching one goes, so the settings are no longer saved.
        try await swipe(labels[0], thenTap: "Delete")
        #expect(try await eventually { !app.buttons[labels[0]].exists && saveRow.exists })

        // In edit mode, where a tap doesn't use a favorite and the save row is off.
        app.buttons["Edit"].tap()
        #expect(try await eventually { app.buttons["Done"].exists && !app.buttons["Close"].exists })
        try await waitUntilStill(saveRow)
        #expect(!saveRow.isEnabled)
        #expect(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Reorder'")).count == 2)
        // While editing, iOS 27 puts "Remove" at the start of each row's label.
        func row(_ label: String) -> XCUIElement {
            app.buttons.matching(NSPredicate(format: "label IN %@", [label, "Remove, \(label)"])).firstMatch
        }
        row(labels[1]).tap()
        try await Task.sleep(for: .seconds(1))
        #expect(app.buttons["Done"].exists, "The list stays open")
        for label in labels[1...] {
            // On iOS 18, the red button has no element of its own, so this taps where it is.
            row(label).coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.5))
                .withOffset(CGVector(dx: 27, dy: 0)).tap()
            let delete = app.buttons["Delete"]
            try #require(await eventually { delete.isHittable })
            delete.tap()
            #expect(try await eventually { !row(label).exists })
        }

        // Deleting the last one leaves edit mode.
        #expect(try await eventually { app.staticTexts["No favorites yet"].exists && app.buttons["Close"].exists })
        #expect(!app.buttons["Edit"].exists && !app.buttons["Done"].exists)
        #expect(saveRow.isEnabled)
        app.buttons["Close"].tap()
        #expect(try await eventually { star.isHittable })
        #expect(star.value as? String == "This sound isn’t saved")
        #expect(app.buttons["Left ear readout"].label == "Left ear, 200 hertz", "The sound never changed")
    }

    @Test func draggingReordersFavorites() async throws {
        let labels = SavedFavorite.examples.map(\.label)
        try await launch(favorites: SavedFavorite.examples)
        try await openFavorites()
        app.buttons["Edit"].tap()
        let handles = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Reorder'"))
        try #require(await eventually { handles.count == 3 })
        try await waitUntilStill(handles.element(boundBy: 2))
        let first = handles.element(boundBy: 0).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: -0.5))
        handles.element(boundBy: 2).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .press(forDuration: 0.5, thenDragTo: first)
        app.buttons["Done"].tap()
        #expect(try await eventually {
            let tops = [labels[2], labels[0], labels[1]].map { app.buttons[$0] }.filter(\.exists).map(\.frame.minY)
            return tops.count == 3 && tops == tops.sorted()
        }, "The last one is now first")
    }

    @Test func starIsEasyToTapBesideTheLongestBeat() async throws {
        try await launch()
        let beat = app.descendants(matching: .any)["Beat"].firstMatch
        let waves = app.images["Left ear, right ear, and combined waves"].frame
        let left = app.buttons["Left ear readout"]
        try await type("40", into: left)
        #expect(try await eventually { left.isHittable && left.label == "Left ear, 40 hertz" })
        try await type("999.5", into: app.buttons["Right ear readout"])
        #expect(try await eventually { beat.label.hasPrefix("959.5 hertz beat") })
        #expect(app.images["Left ear, right ear, and combined waves"].frame == waves, "A long reading moves nothing below it")
        #expect(abs(beat.frame.midX - app.frame.midX) < 1)
        #expect(star.isHittable)
        // Frames at a fraction of a point come with tiny rounding errors.
        #expect(star.frame.width >= 43.999 && star.frame.height >= 43.999)
        #expect(abs(app.frame.maxX - star.frame.maxX - Self.buttonMargin) < 1)
    }

    @Test func largestTextSizeReachesTheFavorites() async throws {
        try await launch(favorites: SavedFavorite.examples, [
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
        ])
        #expect(star.isHittable)
        #expect(star.frame.maxY <= app.descendants(matching: .any)["Beat"].firstMatch.frame.minY, "It's on its own line")
        try await openFavorites()
        let last = app.buttons[SavedFavorite.examples[2].label]
        var isReachable = false
        for _ in 0..<8 where !isReachable {
            isReachable = try await eventually(within: 1) { last.exists && last.isHittable }
            if !isReachable { app.swipeUp() }
        }
        try #require(isReachable)
        try await waitUntilStill(last)
        last.tap()
        #expect(try await eventually { star.isHittable && star.value as? String == "This sound is saved as Reading" })
    }

    /// Shows at most one favorite. The audit enlarges the text as it measures,
    /// and on iOS 18 it misreports any row that this pushes off the screen.
    @Test(arguments: [nil, 0, 1])
    func favoritesPassTheAccessibilityAudit(example: Int?) async throws {
        try await launch(favorites: example.map { [SavedFavorite.examples[$0]] } ?? [])
        try await openFavorites()
        let problems = try auditIssues().filter { !isFalseAlarm($0) }.map { issue in
            "\(issue.detailedDescription) [\(issue.element.map { "\($0) \($0.frame)" } ?? "no element")]"
        }
        #expect(problems.isEmpty, "\(problems.joined(separator: "\n"))")
    }

    /// Whether an issue is about something that a sheet's card on an iPad covers
    /// or cuts in two. A phone's sheet has nothing around it.
    private func isBehindCard(_ issue: XCUIAccessibilityAuditIssue) -> Bool {
        guard Self.isPad else { return false }
        // It sees the text of the dimmed screen around the card, which isn't there
        // for VoiceOver, and can't name it, or a row that the card's edge cuts.
        guard let element = issue.element else {
            return [.elementDetection, .textClipped, .contrast].contains(issue.auditType)
        }
        let frame = element.frame, area = sheetArea
        return frame.minY < app.navigationBars.firstMatch.frame.maxY || frame.maxY > area.maxY - 1
    }

    /// Issues with parts of the list that the system draws.
    private func isFalseAlarm(_ issue: XCUIAccessibilityAuditIssue) -> Bool {
        if isBehindCard(issue) { return true }
        let label = issue.element?.label
        if label == "Edit" || label == "Close" {
            // The system limits how much toolbar text grows.
            if issue.auditType == .dynamicType { return true }
            // White text on dark glass, which the audit can't measure.
            if #available(iOS 26, *) { return issue.auditType == .contrast }
            return false
        }
        // The element includes the star above the text, so it doesn't grow as text would.
        return label == "No favorites yet" && issue.auditType == .textClipped
    }

    // MARK: - Layers

    private var layersButton: XCUIElement { app.buttons["layersButton"] }
    private var beat: XCUIElement { app.descendants(matching: .any)["Beat"].firstMatch }

    private static let largestOrdinaryTextSize = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryXXXL"]
    private static let largestTextSize = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
    /// Three pairs with different beats, and three with the longest beats there can be.
    private static let differentPairs = [(300.0, 310.0), (500.0, 503.0)]
    private static let longestPairs = [(40.0, 998.5), (40.0, 997.5)]

    private func pairSwitch(_ name: String) -> XCUIElement { app.switches["\(name) pair switch"] }

    private func openLayers() async throws {
        layersButton.tap()
        let bar = app.navigationBars["Layers"]
        try #require(await eventually { bar.exists })
        try await waitUntilStill(bar)
    }

    private func closeSheet() async throws {
        app.buttons["Close"].tap()
        try #require(await eventually { !app.buttons["Close"].exists && layersButton.isHittable })
    }

    private func flip(_ name: String) async throws { try await flip(pairSwitch(name)) }

    /// Only the switch itself responds to a tap, not the rest of its row.
    private func flip(_ control: XCUIElement) async throws {
        try await waitUntilStill(control)
        let before = control.value as? String
        control.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 0.5)).withOffset(CGVector(dx: -40, dy: 0)).tap()
        try #require(await eventually { control.value as? String != before })
        try await waitUntilStill(control)
    }

    /// XCTest can't look up names this long in the usual way.
    private func row(_ favorite: SavedFavorite) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label == %@", favorite.label)).firstMatch
    }

    /// Keeps a picture with the test's results, to check by eye.
    private func keepScreenshot(_ name: String) {
        Attachment.record(app.screenshot().pngRepresentation, named: "\(name).png")
    }

    @Test func addingASecondPair() async throws {
        try await launch()
        #expect(layersButton.label == "Layers" && layersButton.value as? String == "Off")
        try await openLayers()
        #expect(app.staticTexts["Every pair plays at the same volume. The waves on the main screen show the first pair."].exists)
        #expect(app.descendants(matching: .any)["First pair, left 200 hertz, right 206 hertz, 6 hertz beat"].exists)
        for name in ["Second", "Third"] {
            #expect(pairSwitch(name).label == "\(name) pair" && pairSwitch(name).value as? String == "Off")
        }
        let left = app.buttons["Second pair, left ear readout"]
        let right = app.buttons["Second pair, right ear readout"]
        #expect(!left.exists)
        keepScreenshot("Layers off")

        try await flip("Second")
        #expect(try await eventually { left.exists && left.label == "Second pair, left ear, 300 hertz" })
        #expect(right.label == "Second pair, right ear, 306 hertz")
        #expect(app.sliders["Second pair, left ear slider"].value as? String == "300 hertz")
        #expect(pairSwitch("Second").value as? String == "On, 6 hertz beat")
        #expect(pairSwitch("Third").value as? String == "Off")
        #expect(!app.staticTexts["Second pair hint"].exists)
        try await closeSheet()
        #expect(layersButton.value as? String == "1 extra pair on")
        #expect(beat.label == "6 hertz beat, Theta · Deep meditation", "The same beat is only shown once")

        // Each button changes only its own value, though they share a list row.
        try await openLayers()
        app.buttons["Second pair, right ear plus"].tap()
        #expect(try await eventually { right.label == "Second pair, right ear, 306.5 hertz" })
        app.buttons["Second pair, left ear minus"].tap()
        #expect(try await eventually { left.label == "Second pair, left ear, 299.5 hertz" })
        #expect(right.label == "Second pair, right ear, 306.5 hertz" && !app.alerts.firstMatch.exists)
        #expect(app.staticTexts["Second pair hint"].exists, "299.5 is less than 100 from 200")
        try await type("300", into: left)
        #expect(try await eventually { left.label == "Second pair, left ear, 300 hertz" })
        try await type("310", into: right)
        #expect(try await eventually { pairSwitch("Second").value as? String == "On, 10 hertz beat" })
        #expect(try await eventually { !app.staticTexts["Second pair hint"].exists })
        try await closeSheet()
        #expect(beat.label == "6 hertz and 10 hertz beats, Theta and Alpha")
        #expect(app.buttons["Left ear readout"].label == "Left ear, 200 hertz", "The first pair never changed")
        #expect(app.buttons["playButton"].label == "Play", "Nothing starts playing")

        // VoiceOver gets longer words, but the suggested name is the big text itself.
        try await openFavorites()
        saveRow.tap()
        #expect(try await eventually { app.alerts.textFields.firstMatch.value as? String == "6 + 10 Hz beats" })
        #expect(app.alerts.staticTexts["Left 200 · Right 206\nLeft 300 · Right 310\nPink 20%"].exists)
    }

    @Test func pairsKeepPlayingAndRememberTheirValues() async throws {
        try await launch(timerMinutes: 10)
        app.buttons["playButton"].tap()
        #expect(try await eventually { app.buttons["playButton"].label == "Pause" })
        try await openLayers()
        try await flip("Third")
        // Drags like a finger, and keeps the list still.
        let slider = app.sliders["Third pair, right ear slider"]
        let top = pairSwitch("Third").frame.minY
        slider.coordinate(withNormalizedOffset: CGVector(dx: 0.63, dy: 0.5))
            .press(forDuration: 0.1, thenDragTo: slider.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)))
        #expect(try await eventually { slider.value as? String != "306 hertz" })
        #expect(abs(pairSwitch("Third").frame.minY - top) < 1)
        try await Task.sleep(for: .milliseconds(500))
        let chosen = slider.value as? String
        try await flip("Third")
        #expect(try await eventually { !slider.exists })
        try await flip("Second")
        try await flip("Third")
        #expect(try await eventually { slider.exists && slider.value as? String == chosen })
        try await closeSheet()
        #expect(layersButton.value as? String == "2 extra pairs on, some tones too close", "Both have 300 in the left ear")
        #expect(app.buttons["playButton"].label == "Pause", "It never stopped")
        let timeLeft = app.staticTexts["Time left"]
        #expect(timeLeft.label.hasPrefix("9 minutes") && timeLeft.label != "9 minutes, 59 seconds left", "The timer carried on")
    }

    @Test func aFavoriteWithThreePairsComesBack() async throws {
        let example = SavedFavorite.layered[0]
        try await launch(noise: .swells, noiseLevel: 0.5, extraPairs: Self.differentPairs)
        #expect(layersButton.value as? String == "2 extra pairs on")
        #expect(beat.label == "6 hertz, 10 hertz, and 3 hertz beats, Theta, Alpha, and Delta")
        try await openFavorites()
        saveRow.tap()
        try await saveName(example.name)
        try #require(await eventually { row(example).exists && row(example).isSelected })
        try await closeSheet()

        try await openLayers()
        try await flip("Third")
        try await flip("Second")
        try await closeSheet()
        try await choose(.pink)
        #expect(layersButton.value as? String == "Off")
        #expect(beat.label == "6 hertz beat, Theta · Deep meditation")
        #expect(try await eventually { star.value as? String == "This sound isn’t saved" })

        try await openFavorites()
        row(example).tap()
        #expect(try await eventually { star.isHittable && star.value as? String == "This sound is saved as Three speeds" })
        #expect(layersButton.value as? String == "2 extra pairs on")
        #expect(beat.label == "6 hertz, 10 hertz, and 3 hertz beats, Theta, Alpha, and Delta")
        #expect(noiseMenu.value as? String == "Ocean swells" && noiseSlider.value as? String == "50%")
        try await openLayers()
        for (readout, value) in [("Second pair, left ear", 300), ("Second pair, right ear", 310),
                                 ("Third pair, left ear", 500), ("Third pair, right ear", 503)] {
            let element = app.buttons["\(readout) readout"]
            #expect(try await swipeUpUntil { element.exists && element.label == "\(readout), \(value) hertz" })
        }
    }

    /// Nothing in a row may wrap, or it would be taller than one with short text.
    @Test func layeredFavoritesFitInTheList() async throws {
        try await launch(noise: .swells, noiseLevel: 0.5, extraPairs: Self.differentPairs, favorites: SavedFavorite.layered)
        try await openFavorites()
        let rows = SavedFavorite.layered.map(row)
        try #require(await eventually { rows[0].exists && rows[1].exists })
        let line = app.staticTexts["This sound is saved, as Three speeds"].frame.height / 2
        #expect(rows[0].isSelected)
        #expect(abs(rows[0].frame.height - rows[1].frame.height) < 1, "Three beats take no more room than one")
        #expect(rows[0].frame.height < 7.2 * line, "A name and four lines, with the usual space around them")
        keepScreenshot("Favorites with three pairs")
        #expect(try await swipeUpUntil { rows[2].exists && rows[2].isHittable })
        try await waitUntilStill(rows[2])
        #expect(rows[2].frame.height - rows[1].frame.height < line * 1.6, "Only the beat moves to its own line")
        keepScreenshot("Favorites with the longest beats")
    }

    @Test(arguments: [false, true])
    func bothButtonsAreEasyToTapBesideTheLongestBeats(largeText: Bool) async throws {
        try await launch(
            first: (40, 999.5), extraPairs: Self.longestPairs, largeText ? Self.largestOrdinaryTextSize : []
        )
        #expect(beat.label == "959.5 hertz, 958.5 hertz, and 957.5 hertz beats, Too far apart for a clear beat")
        keepScreenshot("Longest beats\(largeText ? ", large text" : "")")
        #expect(abs(beat.frame.midX - app.frame.midX) < 1)
        #expect(abs(layersButton.frame.minX - Self.buttonMargin) < 1 && abs(app.frame.maxX - star.frame.maxX - Self.buttonMargin) < 1)
        #expect(abs(layersButton.frame.midY - star.frame.midY) < 0.6)
        for button in [layersButton, star] {
            // Frames at a fraction of a point come with tiny rounding errors.
            #expect(button.isHittable && button.frame.width >= 43.999 && button.frame.height >= 43.999)
        }
        try await openLayers()
        try await closeSheet()
        try await openFavorites()
        #expect(app.navigationBars["Favorites"].exists)
    }

    /// Everything on the main screen stays where it was, with the timer off and on.
    @Test(arguments: [false, true])
    func pairsMoveNothingOnTheMainScreen(timerOn: Bool) async throws {
        func frames(_ extraPairs: [(Double, Double)]) async throws -> [String: CGRect] {
            try await launch(timerMinutes: timerOn ? 10 : 0, wake: timerOn, extraPairs: extraPairs)
            #expect(layersButton.isHittable && star.isHittable)
            // Where space is tight, the rows move closer together just after launch.
            let lowest = timerOn ? app.staticTexts["Timer explanation"] : app.buttons["Timer length"]
            try await waitUntilStill(lowest)
            // The beat's own frame only fits around the drawn text, which gets
            // smaller as it shrinks. Its lower edge is the end of the row.
            let endOfBeatRow = CGRect(x: 0, y: beat.frame.maxY, width: 0, height: 0)
            return [
                "Layers": layersButton, "Star": star,
                "Waves": app.images["Left ear, right ear, and combined waves"], "Left readout": app.buttons["Left ear readout"],
                "Left slider": app.sliders["Left ear slider"], "Right slider": app.sliders["Right ear slider"],
                "Noise menu": noiseMenu, "Noise slider": noiseSlider, "Play": app.buttons["playButton"], "Lowest": lowest,
            ].mapValues(\.frame).merging(["End of the beat row": endOfBeatRow]) { $1 }
        }
        let one = try await frames([])
        for (extraPairs, reason) in [(Self.differentPairs, "Three beats"), ([(40, 999.5), (100, 106)], "One pair is too far apart")] {
            let several = try await frames(extraPairs)
            for (name, frame) in one {
                let new = try #require(several[name])
                // Far less than a pixel, because the frames come with rounding errors.
                let isSame = abs(new.minY - frame.minY) < 0.01 && abs(new.height - frame.height) < 0.01
                #expect(isSame, "\(reason): \(name) \(frame) became \(new)")
            }
            if !timerOn { try await expectNoScrolling() }
        }
    }

    /// Scrolls through the sheet until each of these has been in reach, and returns their sizes.
    ///
    /// Reads the whole screen once per step. Looking up every element at every
    /// step makes XCTest log so much inside the app that its own logging crashes there.
    private func sizesInLayers(_ names: [String]) async throws -> [String: CGSize] {
        var sizes: [String: CGSize] = [:]
        let top = app.navigationBars["Layers"].frame.maxY
        let area = sheetArea
        // Small steps, so that nothing passes by between two looks.
        for _ in 0..<30 where sizes.count < names.count {
            let screen = try everyElement()
            for name in names where sizes[name] == nil {
                guard let found = screen.first(where: { $0.identifier == name || $0.label == name }),
                      found.frame.midY > top, found.frame.midY < area.maxY,
                      app.descendants(matching: .any)[name].firstMatch.isHittable
                else { continue }
                #expect(found.frame.minX >= 0 && found.frame.maxX <= app.frame.maxX, "\(name) fits the width")
                sizes[name] = found.frame.size
            }
            // Along the edge, where there are no controls to move by accident.
            point(0.01, 0.8, in: area).press(forDuration: 0.05, thenDragTo: point(0.01, 0.45, in: area))
            try await Task.sleep(for: .milliseconds(300))
        }
        return sizes
    }

    /// Also measures that all the text grows, because the audit can't. See `layersPassTheAccessibilityAudit`.
    @Test func largestTextSizeReachesEveryLayer() async throws {
        let ears = ["Second pair, left ear", "Second pair, right ear", "Third pair, left ear", "Third pair, right ear"]
        let texts = ears.map { "\($0) readout" } + [
            "First pair, left 200 hertz, right 206 hertz, 6 hertz beat", "Second pair switch", "Second pair hint", "Second pair move",
            "Third pair switch",
            "Every pair plays at the same volume. The waves on the main screen show the first pair.",
        ]
        let controls = ears.flatMap { ["\($0) minus", "\($0) plus", "\($0) slider"] }
        let extraPairs = [(210.0, 220.0), (500.0, 504.0)]
        try await launch(extraPairs: extraPairs)
        try await openLayers()
        let usual = try await sizesInLayers(texts)

        try await launch(extraPairs: extraPairs, Self.largestTextSize)
        #expect(layersButton.isHittable && star.isHittable)
        #expect(layersButton.frame.maxY <= beat.frame.minY && layersButton.frame.midX < app.frame.midX)
        #expect(abs(layersButton.frame.midY - star.frame.midY) < 0.6, "They share a line")
        try await openLayers()
        keepScreenshot("Layers, largest text")
        let large = try await sizesInLayers(texts + controls)
        keepScreenshot("Layers, largest text, end")
        for name in controls { #expect(large[name] != nil, "\(name) is in reach") }
        for name in texts {
            let before = try #require(usual[name])
            let after = try #require(large[name])
            // On an iPad, this button's text still fits on one line.
            let growth = Self.isPad && name == "Second pair move" ? 1.5 : 1.8
            #expect(after.height > growth * before.height, "\(name) grows from \(before.height) to \(after.height)")
        }
    }

    /// Leaves out the audit's check that text can grow. For that, it enlarges the
    /// text and then measures it, which pushes the lower rows off the screen and
    /// makes it report them. `largestTextSizeReachesEveryLayer` measures them instead.
    @Test(arguments: [false, true])
    func layersPassTheAccessibilityAudit(bothOn: Bool) async throws {
        try await launch(extraPairs: bothOn ? Self.differentPairs : [])
        try await openLayers()
        let problems = try auditIssues().filter { !isFalseAlarm($0) && $0.auditType != .dynamicType }.map { issue in
            "\(issue.detailedDescription) [\(issue.element.map { "\($0) \($0.frame)" } ?? "no element")]"
        }
        #expect(problems.isEmpty, "\(problems.joined(separator: "\n"))")
    }

    @Test func threeBeatsPassTheAccessibilityAudit() async throws {
        try await launch(timerMinutes: 10, extraPairs: Self.differentPairs)
        let problems = try await auditProblems()
        #expect(problems.isEmpty, "\(problems.map(\.description).joined(separator: "\n"))")
    }

    // MARK: - Tones that are too close

    private func hint(_ name: String) -> XCUIElement { app.staticTexts["\(name) pair hint"] }
    private func moveButton(_ name: String) -> XCUIElement { app.buttons["\(name) pair move"] }

    /// Whether a pair in the Layers sheet has these values and no warning.
    private func isClear(_ name: String, left: String, right: String) -> Bool {
        app.buttons["\(name) pair, left ear readout"].label == "\(name) pair, left ear, \(left) hertz"
            && app.buttons["\(name) pair, right ear readout"].label == "\(name) pair, right ear, \(right) hertz"
            && !hint(name).exists && !moveButton(name).exists
    }

    /// The warning has a list row of its own, but looks like part of the one above.
    /// The space is 12 points on iOS 18. Later sliders reach about 5 points into it.
    private var isHintInPlace: Bool {
        (6...12.5).contains(hint("Second").frame.minY - app.sliders["Second pair, right ear slider"].frame.maxY)
    }

    @Test func movingAPairToAClearSpot() async throws {
        try await launch(extraPairs: [(300, 306)])
        #expect(layersButton.label == "Layers" && layersButton.value as? String == "1 extra pair on")
        try await type("210", into: app.buttons["Left ear readout"])
        #expect(try await eventually { layersButton.value as? String == "1 extra pair on, some tones too close" })
        #expect(layersButton.label == "Layers")

        try await openLayers()
        #expect(hint("Second").exists && isHintInPlace)
        #expect(moveButton("Second").label == "Move second pair to a clear spot")
        #expect(!hint("Third").exists && !moveButton("Third").exists)
        keepScreenshot("Layers with a warning")
        moveButton("Second").tap()
        #expect(try await eventually { isClear("Second", left: "310", right: "316") })
        #expect(pairSwitch("Second").value as? String == "On, 6 hertz beat")
        #expect(pairSwitch("Third").value as? String == "Off")
        keepScreenshot("Layers after a move")
        try await closeSheet()
        #expect(layersButton.value as? String == "1 extra pair on")
        #expect(app.buttons["Left ear readout"].label == "Left ear, 210 hertz", "The first pair stays")
        #expect(app.buttons["Right ear readout"].label == "Right ear, 206 hertz")
        #expect(app.buttons["playButton"].label == "Play", "Nothing starts playing")
    }

    @Test func movingAPairWhilePlayingChangesNothingElse() async throws {
        try await launch(timerMinutes: 10, extraPairs: [(300, 306), (210, 216)])
        let timeLeft = app.staticTexts["Time left"]
        /// Such as 53, from "9 minutes, 53 seconds left".
        func seconds() -> Int? {
            guard timeLeft.exists, timeLeft.label.hasPrefix("9 minutes, ") else { return nil }
            return timeLeft.label.split(separator: " ").dropFirst(2).first.flatMap { Int($0) }
        }
        app.buttons["playButton"].tap()
        // Long enough that a timer that starts again would show more than this.
        try #require(await eventually(within: 15) { seconds().map { $0 <= 52 } ?? false })
        let before = try #require(seconds())
        try await openLayers()
        // All of it, because a tap at the edge of the screen can get lost.
        #expect(try await swipeUpUntil { moveButton("Third").exists && moveButton("Third").frame.maxY < app.frame.maxY - 40 })
        try await waitUntilStill(moveButton("Third"))
        moveButton("Third").tap()
        #expect(try await eventually { isClear("Third", left: "100", right: "106") })
        try await closeSheet()
        #expect(try #require(seconds()) < before, "The timer carried on")
        #expect(app.buttons["playButton"].label == "Pause", "It never stopped")
        #expect(layersButton.value as? String == "2 extra pairs on")
        #expect(noiseMenu.value as? String == "Pink noise" && noiseSlider.value as? String == "20%")
    }

    @Test func aPairWithNoClearSpotOffersNoMove() async throws {
        try await launch(first: (100, 1_000), extraPairs: [(40, 1_000)])
        #expect(layersButton.value as? String == "1 extra pair on, some tones too close")
        try await openLayers()
        #expect(hint("Second").exists && !moveButton("Second").exists)
    }

    /// Several buttons are right above it, and it looks smaller than what responds to a tap.
    @Test func theMoveButtonIsEasyToTapAndMindsItsOwnBusiness() async throws {
        try await launch(extraPairs: [(210, 216)])
        try await openLayers()
        app.buttons["Second pair, right ear plus"].tap()
        app.buttons["Second pair, left ear minus"].tap()
        #expect(try await eventually { app.buttons["Second pair, left ear readout"].label == "Second pair, left ear, 209.5 hertz" })
        #expect(app.buttons["Second pair, right ear readout"].label == "Second pair, right ear, 216.5 hertz")
        hint("Second").tap()
        try await Task.sleep(for: .seconds(1))
        #expect(moveButton("Second").exists && hint("Second").exists, "Nothing else moves the pair")

        let area = moveButton("Second").frame
        #expect(area.width >= 44 && area.height >= 43.9)
        #expect(area.minY >= hint("Second").frame.maxY - 0.1)
        // Its very top and bottom work too, from the same start each time.
        for y in [area.minY + 1, area.maxY - 1] {
            try await type("209.5", into: app.buttons["Second pair, left ear readout"])
            try await type("216.5", into: app.buttons["Second pair, right ear readout"])
            try #require(await eventually { moveButton("Second").exists && moveButton("Second").isHittable })
            try await waitUntilStill(moveButton("Second"))
            #expect(abs(moveButton("Second").frame.minY - area.minY) < 1)
            app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: area.midX, dy: y)).tap()
            #expect(try await eventually { isClear("Second", left: "300", right: "307") })
            #expect(!app.alerts.firstMatch.exists)
            try await Task.sleep(for: .milliseconds(500))
        }
    }

    /// The warning's row comes and goes below the slider during a single drag.
    @Test func draggingThroughAClashIsNeverInterrupted() async throws {
        try await launch(extraPairs: [(300, 306)])
        try await openLayers()
        let slider = app.sliders["Second pair, left ear slider"]
        func drag(from start: Double, to end: Double) async throws {
            slider.coordinate(withNormalizedOffset: CGVector(dx: start, dy: 0.5)).press(
                forDuration: 0.1, thenDragTo: slider.coordinate(withNormalizedOffset: CGVector(dx: end, dy: 0.5)),
                withVelocity: .slow, thenHoldForDuration: 0.1
            )
            // XCTest drops a tap that comes too soon after a drag.
            try await Task.sleep(for: .milliseconds(500))
        }
        // From 300 to about 80, past the first pair's 200.
        try await drag(from: 0.62, to: 0.23)
        let low = try #require((slider.value as? String)?.split(separator: " ").first.flatMap { Double($0) })
        #expect(low < 100 && !hint("Second").exists, "It went all the way, to \(low)")
        try await drag(from: 0.24, to: 0.5)
        let middle = try #require((slider.value as? String)?.split(separator: " ").first.flatMap { Double($0) })
        #expect((150...260).contains(middle) && hint("Second").exists && isHintInPlace, "It stopped at \(middle)")
    }

    /// Compares the whole screen, with and without the sign. The beat is the same in both.
    @Test(arguments: [false, true])
    func theSignMovesNothingOnTheMainScreen(timerOn: Bool) async throws {
        func screen(_ pair: (Double, Double), layersValue: String) async throws -> [(name: String, frame: CGRect)] {
            try await launch(timerMinutes: timerOn ? 10 : 0, wake: timerOn, extraPairs: [pair])
            // Where space is tight, the rows move closer together just after launch.
            try await waitUntilStill(timerOn ? app.staticTexts["Timer explanation"] : app.buttons["Timer length"])
            #expect(layersButton.isHittable && layersButton.value as? String == layersValue)
            keepScreenshot("Main screen, \(layersValue)\(timerOn ? ", timer on" : "")")
            return try everyElement().map { ("\($0.elementType.rawValue) \($0.identifier) \($0.label)", $0.frame) }
        }
        let without = try await screen((300, 306), layersValue: "1 extra pair on")
        if !timerOn { try await expectNoScrolling() }
        let with = try await screen((210, 216), layersValue: "1 extra pair on, some tones too close")
        if !timerOn { try await expectNoScrolling() }

        #expect(with.map(\.name) == without.map(\.name), "The sign has no element of its own")
        for name in ["layersButton", "favoritesButton", "Beat", "Left ear slider", "Noise slider", "Timer length", "playButton"] {
            #expect(with.contains { $0.name.contains(name) }, "\(name) is among them")
        }
        for (new, old) in zip(with, without) {
            // Far less than a pixel, because the frames come with rounding errors.
            let isSame = [(new.frame.minX, old.frame.minX), (new.frame.minY, old.frame.minY),
                          (new.frame.width, old.frame.width), (new.frame.height, old.frame.height)]
                .allSatisfy { abs($0 - $1) < 0.01 }
            #expect(isSame, "\(old.name) \(old.frame) became \(new.frame)")
        }
    }

    /// Also takes pictures, to check by eye that the sign is readable and touches no text.
    /// `bothButtonsAreEasyToTapBesideTheLongestBeats` takes the others with the longest beats.
    @Test(arguments: [false, true])
    func largestTextSizeKeepsTheSignAndTheMoveButtonWhole(longestBeats: Bool) async throws {
        try await launch(
            first: longestBeats ? (40, 999.5) : (200, 206), extraPairs: longestBeats ? Self.longestPairs : [(210, 220)],
            Self.largestTextSize
        )
        #expect((layersButton.value as? String)?.hasSuffix("some tones too close") == true)
        #expect(layersButton.isHittable && layersButton.frame.maxY <= beat.frame.minY)
        keepScreenshot("Sign, largest text\(longestBeats ? ", longest beats" : "")")
        guard !longestBeats else { return }

        try await openLayers()
        let button = moveButton("Second")
        // Drags along the edge, where there are no controls to move by accident.
        for _ in 0..<8 where !button.exists || button.frame.maxY > app.frame.maxY - 40 {
            scrollDown()
            try await Task.sleep(for: .milliseconds(300))
        }
        try await waitUntilStill(button)
        keepScreenshot("Layers, largest text, move button")
        #expect(button.frame.minY >= hint("Second").frame.maxY - 0.1, "It covers none of the warning")
        #expect(button.frame.minX >= 0 && button.frame.maxX <= app.frame.maxX)
        button.tap()
        #expect(try await eventually { !button.exists && !hint("Second").exists })
    }

    /// Leaves out the check that text can grow, as `layersPassTheAccessibilityAudit` does.
    @Test func aWarningPassesTheAccessibilityAudit() async throws {
        try await launch(extraPairs: [(210, 216)])
        try await openLayers()
        #expect(hint("Second").exists && moveButton("Second").exists)
        let problems = try auditIssues().filter { !isFalseAlarm($0) && $0.auditType != .dynamicType }.map { issue in
            "\(issue.detailedDescription) [\(issue.element.map { "\($0) \($0.frame)" } ?? "no element")]"
        }
        #expect(problems.isEmpty, "\(problems.joined(separator: "\n"))")
    }

    @Test func theSignPassesTheAccessibilityAudit() async throws {
        try await launch(timerMinutes: 45, extraPairs: [(210, 216)])
        #expect(layersButton.value as? String == "1 extra pair on, some tones too close")
        let problems = try await auditProblems()
        #expect(problems.isEmpty, "\(problems.map(\.description).joined(separator: "\n"))")
    }

    // MARK: - iPad

    /// The tests run full screen, where the 11-inch iPad is one column when it's
    /// upright, and side by side when it's on its side.
    private static let isPad = UIDevice.current.userInterfaceIdiom == .pad

    /// How far Layers and the star are from the edges.
    private static let buttonMargin = isPad ? 24.0 : 8

    /// Every test here also turns it back, or the next ones would start sideways.
    private func turn(sideways: Bool) async throws {
        XCUIDevice.shared.orientation = sideways ? .landscapeLeft : .portrait
        guard app.state == .runningForeground else { return }
        try #require(await eventually(within: 10) { (app.frame.width > app.frame.height) == sideways })
        try await waitUntilStill(app.buttons["playButton"])
    }

    private func turnBack() { XCUIDevice.shared.orientation = .portrait }

    /// Launches first, because an iPad that's already on its side can take a moment to turn the app.
    private func launchOnPad(sideways: Bool, timerMinutes: Int = 0, everythingOn: Bool = false, _ arguments: [String] = []) async throws {
        try await launch(
            timerMinutes: timerMinutes, wake: everythingOn, easesIn: everythingOn,
            startsWithBell: everythingOn, endsWithBell: everythingOn, arguments
        )
        let screen = XCUIApplication(bundleIdentifier: "com.apple.springboard").frame.size
        try #require(
            max(app.frame.width, app.frame.height) == max(screen.width, screen.height)
                && min(app.frame.width, app.frame.height) == min(screen.width, screen.height),
            "Make the app's window full screen on this iPad first"
        )
        try await turn(sideways: sideways)
    }

    /// The beat and what's beside and below it.
    private var mainParts: [XCUIElement] {
        [beat, layersButton, star, app.images["Left ear, right ear, and combined waves"], app.buttons["playButton"], settingsButton]
    }

    /// What's in the column or the panel, from the top down.
    private var controls: [XCUIElement] {
        ["Left", "Right"].flatMap { ear in
            ["minus", "readout", "plus"].map { app.buttons["\(ear) ear \($0)"] } + [app.sliders["\(ear) ear slider"]]
        } + [toneSlider, noiseMenu, noiseSlider, timerButton]
    }

    @Test(.onlyOnAnIPad, arguments: [false, true], [false, true])
    func everythingIsInReachOnAnIPad(sideways: Bool, timerOn: Bool) async throws {
        defer { turnBack() }
        try await launchOnPad(sideways: sideways, timerMinutes: timerOn ? 10 : 0, everythingOn: timerOn)
        let hint = app.staticTexts["Use headphones to hear the beat."]
        let texts = timerOn ? [explanation, hint] : [hint]
        let elements = mainParts + controls + texts
        let frames = elements.map(\.frame)
        for (element, frame) in zip(elements, frames) {
            #expect(element.isHittable, "\(element)")
            #expect(app.frame.contains(frame), "\(element) \(frame)")
        }
        // Rounded slider ends and the noise menu may touch.
        for (index, frame) in frames.enumerated() {
            for (otherIndex, other) in frames.enumerated().dropFirst(index + 1) {
                let overlap = frame.intersection(other)
                #expect(overlap.isNull || min(overlap.width, overlap.height) < 1, "\(elements[index]) \(frame) and \(elements[otherIndex]) \(other)")
            }
        }

        let slider = app.sliders["Left ear slider"].frame, play = app.buttons["playButton"].frame
        #expect(abs(play.width - 84) < 0.6, "There's room for the largest one")
        #expect(abs(play.midX - beat.frame.midX) < 1 && abs(settingsButton.frame.midY - play.midY) < 0.6)
        #expect(abs(layersButton.frame.minX - 24) < 1 && abs(settingsButton.frame.midX - star.frame.midX) < 0.6)
        if sideways {
            #expect(mainParts.allSatisfy { $0.frame.maxX < slider.minX }, "The panel is beside everything else")
        } else {
            #expect(slider.width <= 560.1 && abs(slider.midX - app.frame.midX) < 1, "The controls are in a centered column")
            #expect(frames.suffix(controls.count + texts.count).allSatisfy { $0.maxY <= play.minY })
            #expect(abs(app.frame.maxX - star.frame.maxX - 24) < 1)
        }

        // Beside the controls, inside the column's window or the panel.
        func point(_ y: Double) -> XCUICoordinate {
            app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: slider.minX - 14, dy: y * app.frame.height))
        }
        point(0.6).press(forDuration: 0.05, thenDragTo: point(0.3))
        try await Task.sleep(for: .seconds(1))
        #expect(app.sliders["Left ear slider"].frame == slider, "Nothing scrolls")
        keepScreenshot("iPad \(sideways ? "sideways" : "upright"), timer \(timerOn ? "on" : "off")")
    }

    @Test(.onlyOnAnIPad) func turningKeepsPlayingWithTheTimerSheetOpen() async throws {
        defer { turnBack() }
        try await launchOnPad(sideways: false, timerMinutes: 10)
        app.buttons["playButton"].tap()
        let timeLeft = app.staticTexts["Time left"]
        func seconds() -> Int? {
            let numbers = timeLeft.label.split { !$0.isNumber }.compactMap { Int($0) }
            return timeLeft.label.contains("minute") && numbers.count == 2 ? 60 * numbers[0] + numbers[1] : nil
        }
        try #require(await eventually(within: 10) { timeLeft.exists && timeLeft.label.hasPrefix("9 minutes, 5") })
        let before = try #require(seconds())
        let start = ContinuousClock.now
        try await openTimerSheet()
        for sideways in [true, false, true] {
            try await turn(sideways: sideways)
            #expect(app.navigationBars["Timer"].exists && tenMinutes.isSelected, "The sheet stays open")
        }
        keepScreenshot("iPad sideways, Timer sheet")
        try await closeSheet()
        #expect(app.buttons["playButton"].label == "Pause", "It's still playing")
        let elapsed = Int((ContinuousClock.now - start).components.seconds)
        let after = try #require(seconds())
        #expect(abs(before - after - elapsed) <= 3, "\(before) seconds left became \(after) after \(elapsed)")
    }

    @Test(.onlyOnAnIPad, arguments: [false, true])
    func turningKeepsAFrequencyThatIsBeingTyped(startsSideways: Bool) async throws {
        defer { turnBack() }
        try await launchOnPad(sideways: startsSideways)
        app.buttons["Right ear readout"].tap()
        let field = app.alerts.textFields.firstMatch
        try #require(await eventually { field.exists })
        field.typeText("432.5")
        for sideways in [!startsSideways, startsSideways, !startsSideways] {
            XCUIDevice.shared.orientation = sideways ? .landscapeLeft : .portrait
            try #require(await eventually(within: 10) { (app.frame.width > app.frame.height) == sideways })
            try await Task.sleep(for: .seconds(1))
            #expect(app.alerts["Right ear frequency"].exists && field.value as? String == "432.5")
        }
        app.alerts.buttons["Set"].tap()
        #expect(try await eventually { app.buttons["Right ear readout"].label == "Right ear, 432.5 hertz" })
    }

    @Test(.onlyOnAnIPad, arguments: [false, true], [0, 10])
    func anIPadPassesTheAccessibilityAudit(sideways: Bool, minutes: Int) async throws {
        defer { turnBack() }
        try await launchOnPad(sideways: sideways, timerMinutes: minutes, everythingOn: minutes > 0)
        let problems = try await auditProblems()
        #expect(problems.isEmpty, "\(problems.map(\.description).joined(separator: "\n"))")
    }

    @Test(.onlyOnAnIPad, arguments: [false, true])
    func largestTextSizeReachesEverythingOnAnIPad(sideways: Bool) async throws {
        defer { turnBack() }
        try await launchOnPad(sideways: sideways, timerMinutes: 10, everythingOn: true, Self.largestTextSize)
        let play = app.buttons["playButton"].frame
        #expect(app.buttons["playButton"].isHittable && settingsButton.isHittable && layersButton.isHittable && star.isHittable)
        #expect(abs(play.midX - app.frame.midX) < 1, "It's one column either way")
        for element in controls + [explanation, app.staticTexts["Use headphones to hear the beat."]] {
            var isReached = false
            for _ in 0..<3 where !isReached { isReached = try await scrollsClearOfPlayButton(element) }
            #expect(isReached, "\(element)")
            #expect(element.frame.minX >= 0 && element.frame.maxX <= app.frame.maxX)
        }
    }

    /// Sideways is where a sheet has the least height. Tapping beside one closes it.
    @Test(.onlyOnAnIPad) func sheetsScrollToTheirEndSideways() async throws {
        defer { turnBack() }
        // Enough favorites to need scrolling.
        let favorites = (1...14).map { SavedFavorite(name: "Favorite \($0)", left: 200, right: 206, noise: 0.2, label: "") }
        try await launch(timerMinutes: 10, extraPairs: Self.differentPairs, favorites: favorites)
        try await turn(sideways: true)
        let version = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Version, '")).firstMatch
        let lastFavorite = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Favorite 14, '")).firstMatch
        let layersEnd = app.staticTexts["Every pair plays at the same volume. The waves on the main screen show the first pair."]
        for (title, button, last) in [("Timer", timerButton, healthSwitch), ("Layers", layersButton, layersEnd),
                                      ("Favorites", star, lastFavorite), ("Settings", settingsButton, version)] {
            button.tap()
            let bar = app.navigationBars[title]
            try #require(await eventually { bar.exists })
            try await waitUntilStill(bar)
            #expect(bar.frame.minX > 100 && bar.frame.maxX < app.frame.maxX - 100, "It's a card in the middle")
            try await reveal(last)
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: 0.5)).tap()
            #expect(try await eventually { !bar.exists && button.isHittable }, "\(title) closes")
        }
    }

    // MARK: - Helpers

    /// The open sheet, less its title. It fills the screen on a phone, and is a card on an iPad.
    private var sheetArea: CGRect {
        guard Self.isPad else { return app.frame }
        let list = app.collectionViews.firstMatch
        return list.exists ? list.frame : app.frame
    }

    /// A part of the way across and down an area of the screen.
    private func point(_ x: Double, _ y: Double, in area: CGRect) -> XCUICoordinate {
        app.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: area.minX + x * area.width, dy: area.minY + y * area.height))
    }

    /// Everything on the screen, from the top down, in a single look.
    private func everyElement() throws -> [any XCUIElementSnapshot] {
        try everyElement(under: ()) { _, _ in }.map(\.element)
    }

    /// The same, with something that each element works out from what its parent has.
    private func everyElement<Context>(
        under context: Context, _ next: (Context, any XCUIElementSnapshot) -> Context
    ) throws -> [(context: Context, element: any XCUIElementSnapshot)] {
        func flatten(_ element: any XCUIElementSnapshot, under parent: Context) -> [(context: Context, element: any XCUIElementSnapshot)] {
            let context = next(parent, element)
            return [(context, element)] + element.children.flatMap { flatten($0, under: context) }
        }
        return flatten(try app.snapshot(), under: context)
    }

    /// Starts the timer and then pauses it, which is when Reset appears.
    private func pauseTimer() async throws {
        app.buttons["playButton"].tap()
        // The time left is rounded up, so Reset needs a full second to have passed.
        let timeLeft = app.staticTexts["Time left"]
        try #require(await eventually(within: 10) { timeLeft.exists && timeLeft.label.contains(" minutes, 5") })
        app.buttons["playButton"].tap()
        try #require(await eventually { app.buttons["Reset timer"].exists })
    }

    /// Everything the audit finds with the timer on, except for one false alarm.
    private func timerProblems(
        minutes: Int, paused: Bool, noise: Noise = .pink, wake: Bool = false, easesIn: Bool = false
    ) async throws -> [AuditProblem] {
        try await launch(timerMinutes: minutes, wake: wake, easesIn: easesIn, noise: noise)
        guard paused else { return try await auditProblems() }
        try await pauseTimer()
        var problems = try await auditProblems()

        // The audit says that the time left may be clipped, because it measures
        // the longer words that VoiceOver speaks instead of the visible text. A
        // spoken label as short as the text makes it pass.
        let falseAlarm = problems.firstIndex(where: \.isClippedWithoutElement).map { problems.remove(at: $0) }
        withKnownIssue("The audit measures the spoken time left") {
            #expect(falseAlarm == nil)
        }
        return problems
    }

    private struct AuditProblem {
        let description: String
        let isClippedWithoutElement: Bool
    }

    private func auditIssues() throws -> [XCUIAccessibilityAuditIssue] {
        var issues: [XCUIAccessibilityAuditIssue] = []
        try app.performAccessibilityAudit { issue in
            issues.append(issue)
            return true
        }
        return issues
    }

    /// Everything the audit finds, except in elements that the Play button
    /// covers and that scroll into the open.
    private func auditProblems() async throws -> [AuditProblem] {
        let playButton = app.buttons["playButton"].frame
        var problems: [AuditProblem] = []
        var covered: [(element: XCUIElement, problem: AuditProblem)] = []
        for issue in try auditIssues() {
            let element = issue.element.map { "\($0) \($0.frame)" } ?? "no element"
            let problem = AuditProblem(
                description: "\(issue.detailedDescription) [\(element)]",
                isClippedWithoutElement: issue.auditType == .textClipped && issue.element == nil
            )
            if let element = issue.element, element.frame.intersects(playButton) {
                covered.append((element, problem))
            } else {
                problems.append(problem)
            }
        }
        // The Play button itself never scrolls, so its own problems still count.
        for (element, problem) in covered where try await !scrollsClearOfPlayButton(element) {
            problems.append(problem)
        }
        return problems
    }

    /// Checks that every row is above the Play button, and that dragging moves nothing.
    private func expectNoScrolling() async throws {
        let lowest = app.scrollViews.firstMatch.staticTexts.allElementsBoundByIndex.map(\.frame.maxY).max()
        #expect(try #require(lowest) <= app.buttons["playButton"].frame.minY)

        let beat = app.descendants(matching: .any)["Beat"].firstMatch
        let top = beat.frame.minY
        scrollDown()
        try await Task.sleep(for: .seconds(1))
        #expect(beat.frame.minY == top, "The screen doesn't scroll")
    }

    private func scrollsClearOfPlayButton(_ element: XCUIElement) async throws -> Bool {
        let playButton = app.buttons["playButton"].frame
        for _ in 0..<3 {
            if try await eventually(within: 1, { element.isHittable && element.frame.maxY <= playButton.minY }) {
                return true
            }
            scrollDown()
        }
        return try await eventually(within: 1) { element.isHittable && element.frame.maxY <= playButton.minY }
    }

    /// Drags along the left margin, where there are no controls to move by accident.
    private func scrollDown() {
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: 0.5))
            .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: 0.2)))
    }

    private func type(_ text: String, into readout: XCUIElement) async throws {
        readout.tap()
        let field = app.alerts.textFields.firstMatch
        try #require(await eventually { field.exists })
        field.typeText(text)
        app.alerts.buttons["Set"].tap()
    }
}
