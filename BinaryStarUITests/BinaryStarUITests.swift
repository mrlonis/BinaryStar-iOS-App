//
//  BinaryStarUITests.swift
//  BinaryStarUITests
//
//  Created by Matthew Lonis on 12/22/26.
//

import Foundation
import Testing
import XCUIAutomation

/// A favorite for the app to start with.
private struct SavedFavorite {
    let name: String
    let left: Double
    let right: Double
    let noise: Double
    /// Nil is how favorites were stored before there was a choice, which means pink.
    var noiseType: Int?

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

    /// Stored data has to be written as hex in a launch argument, such as "<5b5d>".
    static func launchArgument(for favorites: [SavedFavorite]) throws -> String {
        let entries = favorites.map { favorite -> [String: Any] in
            var sound: [String: Any] = ["left": favorite.left, "right": favorite.right, "noiseLevel": favorite.noise]
            sound["noiseType"] = favorite.noiseType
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

/// One at a time, because the tests share a single app.
@MainActor
@Suite(.serialized)
struct BinaryStarUITests {
    let app = XCUIApplication()

    /// Launch arguments override saved settings, so every test starts the same.
    private func launch(
        timerMinutes: Int = 0, wake: Bool = false, noise: Noise = .pink, noiseLevel: Double = 0.2,
        favorites: [SavedFavorite] = [], _ extraArguments: [String] = []
    ) async throws {
        app.launchArguments = [
            "-leftFrequency", "200", "-rightFrequency", "206", "-noiseLevel", "\(noiseLevel)", "-noiseType", "\(noise.rawValue)",
            "-timerMinutes", "\(timerMinutes)", "-timerEnding", wake ? "1" : "0",
            "-favorites", try SavedFavorite.launchArgument(for: favorites),
        ] + extraArguments
        app.launch()
        try #require(await eventually(within: 10) { app.buttons["playButton"].exists })
    }

    /// Waits for something to become true. The built-in `waitForExistence`
    /// gives up at once, without waiting, after a test relaunches the app.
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
        #expect(!app.buttons["Wake"].exists, "No ending to choose while the timer is off")

        app.buttons["Timer length"].tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH '10 min'")).firstMatch.tap()
        #expect(try await eventually { app.buttons["Wake"].exists })
        app.buttons["Wake"].tap()
        #expect(!timeLeft.exists)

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

    /// Checks the fullest version of the screen at the default text size.
    /// Wake has the longer explanation.
    @Test func everythingFitsWithoutScrolling() async throws {
        try await launch(timerMinutes: 10, wake: true)
        // The iPhone SE is too short for this, so there it only has to scroll far enough.
        if app.frame.height <= 667 {
            #expect(try await scrollsClearOfPlayButton(app.staticTexts["Timer explanation"]))
            #expect(try await scrollsClearOfPlayButton(app.staticTexts["Use headphones to hear the beat."]))
        } else {
            try await expectNoScrolling()
        }
    }

    @Test func timerOffFitsWithoutScrolling() async throws {
        try await launch()
        try await expectNoScrolling()
    }

    @Test func largestTextSizeScrollsToEverything() async throws {
        try await launch(timerMinutes: 10, [
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
        ])
        let ending = app.buttons["Timer ending"]
        #expect(app.buttons["playButton"].isHittable, "Play stays in reach")
        #expect(!ending.isHittable)
        // Waits after each swipe. The built-in waits sometimes give up at once,
        // which would use up every swipe before the screen had moved.
        var isReachable = false
        for _ in 0..<6 where !isReachable {
            app.swipeUp()
            isReachable = try await eventually(within: 2) { ending.isHittable }
        }
        #expect(isReachable)
    }

    @Test(arguments: [false, true], [Noise.pink, .swells])
    private func passesTheAccessibilityAudit(paused: Bool, noise: Noise) async throws {
        var problems = try await timerProblems(minutes: 10, paused: paused, noise: noise)

        // On the iPhone 13 mini, the audit finds text that has no element. It
        // seems to read "Timer" and "10 min" as one line: hiding either one
        // makes it pass, and so does a timer of 45 or 60 minutes. VoiceOver
        // gets both, as `timerRowIsExposedToAccessibility` checks.
        if ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] == "iPhone14,4" {
            let misread = problems.firstIndex(where: \.isTextWithoutElement).map { problems.remove(at: $0) }
            withKnownIssue("The audit reads the timer row as one line") {
                #expect(misread == nil)
            }
            // Only the timer row's text changes, so this catches anything else.
            problems += try await timerProblems(minutes: 45, paused: paused, noise: noise)
        }
        #expect(problems.isEmpty, "\(problems.map(\.description).joined(separator: "\n"))")
    }

    /// The audit accepts targets smaller than 44 points, so this checks the size itself.
    @Test func resetIsEasyToTap() async throws {
        try await launch(timerMinutes: 10)
        try await pauseTimer()
        let reset = app.buttons["Reset timer"].frame
        #expect(reset.width >= 44 && reset.height >= 44)
        for neighbor in [app.sliders["Noise slider"], app.buttons["Timer length"], app.buttons["Sleep"]] {
            #expect(!reset.intersects(neighbor.frame), "Reset doesn't cover \(neighbor)")
        }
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

    /// The menu speaks its current value as part of its label.
    @Test(arguments: [(0, "Timer, Off"), (10, "Timer, 10 minutes")])
    func timerRowIsExposedToAccessibility(minutes: Int, menuLabel: String) async throws {
        try await launch(timerMinutes: minutes)
        let text = app.staticTexts["Timer"]
        let menu = app.buttons["Timer length"]
        try #require(text.exists && menu.exists)
        #expect(text.label == "Timer")
        #expect(menu.label == menuLabel)
        #expect(menu.isEnabled && menu.isHittable)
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
        // Only the iPhone SE uses the smaller space with the timer off.
        let distance = 49.0 + (app.frame.height <= 667 ? 8 : 12)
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
            let starValue = noise == .pink ? "Current settings saved as Evening sit" : "Current settings not saved"
            #expect(try await eventually { star.value as? String == starValue })
            #expect(try await eventually { playButton.label == playLabel })
            #expect(try await eventually {
                abs(noiseSlider.frame.maxY - app.sliders["Right ear slider"].frame.maxY - distance) < 0.6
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
        #expect(try await eventually { star.isHittable && star.value as? String == "Current settings saved as Shore" })

        try await choose(.pink)
        #expect(try await eventually { star.value as? String == "Current settings not saved" })
        try await openFavorites()
        app.buttons["Shore, left 200 hertz, right 206 hertz, ocean surf 20 percent, 6 hertz beat"].tap()
        #expect(try await eventually { star.isHittable && star.value as? String == "Current settings saved as Shore" })
        #expect(noiseMenu.value as? String == "Ocean surf")
        #expect(noiseSlider.label == "Ocean surf" && noiseSlider.value as? String == "20%")
    }

    /// The menu sits between two sliders that people drag, so it can't have the
    /// usual 44 points of height. Every part of what it does have must work.
    @Test(arguments: [false, true])
    func noiseMenuIsEasyToTapBetweenTheSliders(timerOn: Bool) async throws {
        try await launch(timerMinutes: timerOn ? 10 : 0, wake: timerOn, noiseLevel: 0)
        let menu = noiseMenu.frame
        let above = app.sliders["Right ear slider"].frame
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
        try await launch(noiseLevel: 0)
        let right = app.sliders["Right ear slider"]
        right.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .press(forDuration: 0.1, thenDragTo: right.coordinate(withNormalizedOffset: CGVector(dx: -0.05, dy: 0.5)))
        try #require(await eventually { right.value as? String == "40 hertz" })

        // Held by the edge that's closest to the menu.
        for (slider, start, edge) in [(noiseSlider, "0%", 0.15), (right, "40 hertz", 0.85)] {
            #expect(slider.value as? String == start)
            slider.coordinate(withNormalizedOffset: CGVector(dx: 0.04, dy: edge))
                .press(forDuration: 0.1, thenDragTo: slider.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: edge)))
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
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Save current settings'")).firstMatch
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
        #expect(star.value as? String == "Current settings not saved")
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
        #expect(app.staticTexts["Current settings are saved, as 6 Hz beat"].exists)
        #expect(!saveRow.exists, "The same settings can't be saved twice")
        #expect(app.buttons["Edit"].exists && !app.staticTexts["No favorites yet"].exists)
        app.buttons["Close"].tap()
        #expect(try await eventually { star.isHittable && star.value as? String == "Current settings saved as 6 Hz beat" })

        for slider in [app.sliders["Left ear slider"], app.sliders["Noise slider"]] {
            slider.coordinate(withNormalizedOffset: CGVector(dx: slider.identifier == "Noise slider" ? 0.2 : 0.5, dy: 0.5))
                .press(forDuration: 0.1, thenDragTo: slider.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)))
        }
        // XCTest drops a tap that comes too soon after a drag.
        try await Task.sleep(for: .milliseconds(500))
        #expect(try await eventually { star.value as? String == "Current settings not saved" })
        #expect(app.buttons["Left ear readout"].label != "Left ear, 200 hertz")
        #expect(app.sliders["Noise slider"].value as? String != "20%")

        try await openFavorites()
        #expect(!favorite.isSelected)
        favorite.tap()
        #expect(try await eventually { star.isHittable }, "The list closes")
        #expect(star.value as? String == "Current settings saved as 6 Hz beat")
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
        #expect(try await eventually { app.staticTexts["Current settings are saved, as Morning"].exists })

        try await swipe("Morning, left 200 hertz, right 206 hertz, pink noise 20 percent, 6 hertz beat", thenTap: "Rename")
        try #require(await eventually { app.alerts["Rename favorite"].exists })
        #expect(app.alerts.textFields.firstMatch.value as? String == "Morning")
        try await saveName("Night")
        #expect(try await eventually { app.staticTexts["Current settings are saved, as Night"].exists })
    }

    @Test func deletingFavorites() async throws {
        let labels = SavedFavorite.examples.map(\.label)
        try await launch(favorites: SavedFavorite.examples)
        #expect(star.value as? String == "Current settings saved as Evening sit")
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
        #expect(star.value as? String == "Current settings not saved")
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
        #expect(star.frame.width >= 44 && star.frame.height >= 44)
        #expect(abs(app.frame.maxX - star.frame.maxX - 8) < 1)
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
        #expect(try await eventually { star.isHittable && star.value as? String == "Current settings saved as Reading" })
    }

    /// Shows at most one favorite. The audit enlarges the text as it measures,
    /// and on iOS 18 it misreports any row that this pushes off the screen.
    @Test(arguments: [nil, 0, 1])
    func favoritesPassTheAccessibilityAudit(example: Int?) async throws {
        try await launch(favorites: example.map { [SavedFavorite.examples[$0]] } ?? [])
        try await openFavorites()
        let problems = try await auditIssues().filter { !isFalseAlarm($0) }.map { issue in
            "\(issue.detailedDescription) [\(issue.element.map { "\($0) \($0.frame)" } ?? "no element")]"
        }
        #expect(problems.isEmpty, "\(problems.joined(separator: "\n"))")
    }

    /// Issues with parts of the list that the system draws.
    private func isFalseAlarm(_ issue: XCUIAccessibilityAuditIssue) -> Bool {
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

    // MARK: - Helpers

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
    private func timerProblems(minutes: Int, paused: Bool, noise: Noise) async throws -> [AuditProblem] {
        try await launch(timerMinutes: minutes, noise: noise)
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
        let isTextWithoutElement: Bool
        let isClippedWithoutElement: Bool
    }

    /// Runs the audit. Like the built-in waits, it sometimes gives up at once
    /// with an error, without auditing anything, so that gets two more tries.
    private func auditIssues() async throws -> [XCUIAccessibilityAuditIssue] {
        var triesLeft = 2
        while true {
            var issues: [XCUIAccessibilityAuditIssue] = []
            do {
                try app.performAccessibilityAudit { issue in
                    issues.append(issue)
                    return true
                }
                return issues
            } catch let error as NSError where error.domain == "com.apple.dt.XCTest.XCTFuture" && triesLeft > 0 {
                triesLeft -= 1
                try await Task.sleep(for: .milliseconds(500))
            }
        }
    }

    /// Everything the audit finds, except in elements that the Play button
    /// covers and that scroll into the open.
    private func auditProblems() async throws -> [AuditProblem] {
        let playButton = app.buttons["playButton"].frame
        var problems: [AuditProblem] = []
        var covered: [(element: XCUIElement, problem: AuditProblem)] = []
        for issue in try await auditIssues() {
            let element = issue.element.map { "\($0) \($0.frame)" } ?? "no element"
            let problem = AuditProblem(
                description: "\(issue.detailedDescription) [\(element)]",
                isTextWithoutElement: issue.auditType == .elementDetection && issue.element == nil,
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
