//
//  BinaryStarUITests.swift
//  BinaryStarUITests
//
//  Created by Matthew Lonis on 12/22/26.
//

import Testing
import XCUIAutomation

@MainActor
struct BinaryStarUITests {
    let app = XCUIApplication()

    init() {
        app.launch()
    }

    @Test func rapidTappingEndsInTheRightState() async throws {
        let button = app.buttons["playButton"]
        try #require(button.waitForExistence(timeout: 10))
        #expect(button.label == "Play", "Nothing plays on launch")

        // Fixed coordinates skip the wait for the screen to settle, so the taps are fast.
        let center = app.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: button.frame.midX, dy: button.frame.midY))
        for _ in 0..<7 { center.tap() }
        #expect(button.wait(for: \.label, toEqual: "Pause", timeout: 2), "An odd number of taps leaves it playing")
        try await Task.sleep(for: .seconds(2))
        #expect(button.label == "Pause", "It keeps playing")

        for _ in 0..<3 { center.tap() }
        #expect(button.wait(for: \.label, toEqual: "Play", timeout: 2), "It ends paused")
        try await Task.sleep(for: .seconds(2))
        #expect(button.label == "Play")
        #expect(app.state == .runningForeground)
    }
}
