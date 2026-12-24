//
//  BinaryStarUITests.swift
//  BinaryStarUITests
//
//  Created by Matthew Lonis on 12/22/26.
//

import Foundation
import Testing
import XCUIAutomation

/// One at a time, because the tests share a single app.
@MainActor
@Suite(.serialized)
struct BinaryStarUITests {
    let app = XCUIApplication()

    /// Launch arguments override saved settings, so every test starts the same.
    private func launch(timerMinutes: Int = 0, wake: Bool = false, _ extraArguments: [String] = []) async throws {
        app.launchArguments = [
            "-leftFrequency", "200", "-rightFrequency", "206", "-noiseLevel", "0.2",
            "-timerMinutes", "\(timerMinutes)", "-timerEnding", wake ? "1" : "0",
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

    @Test(arguments: [false, true])
    func passesTheAccessibilityAudit(paused: Bool) async throws {
        var problems = try await timerProblems(minutes: 10, paused: paused)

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
            problems += try await timerProblems(minutes: 45, paused: paused)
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
    private func timerProblems(minutes: Int, paused: Bool) async throws -> [AuditProblem] {
        try await launch(timerMinutes: minutes)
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
