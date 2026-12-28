//
//  AudioAlertTests.swift
//  BinaryStarTests
//

import SwiftUI
import Testing
import UIKit
@testable import BinaryStar

/// The real main screen, in a window.
@MainActor
@Suite(.serialized)
struct AudioAlertTests {
    private let player: Player
    private let window: UIWindow

    init() throws {
        let defaults = try #require(UserDefaults(suiteName: "AudioAlertTests-\(UUID().uuidString)"))
        player = Player(defaults: defaults, health: FakeHealth())
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        window = UIWindow(windowScene: scene)
    }

    /// The title of the alert that's showing, if there is one.
    private var alert: UIAlertController? {
        var top = window.rootViewController
        while let next = top?.presentedViewController, !next.isBeingDismissed { top = next }
        return top as? UIAlertController
    }

    private func eventually(_ condition: () -> Bool) async throws -> Bool {
        for _ in 0..<250 where !condition() { try await Task.sleep(for: .milliseconds(20)) }
        return condition()
    }

    private func show(_ sheet: ContentView.Sheet?) async throws {
        let defaults = try #require(UserDefaults(suiteName: "AudioAlertTests-\(UUID().uuidString)"))
        let favorites = Favorites(defaults: defaults)
        window.rootViewController = UIHostingController(rootView: ContentView(player: player, favorites: favorites, ageCheck: AgeCheck(defaults: defaults), openSheet: sheet))
        window.isHidden = false
        try #require(await eventually { (window.rootViewController?.presentedViewController != nil) == (sheet != nil) })
        try await Task.sleep(for: .milliseconds(700))
    }

    @Test(arguments: [nil] + ContentView.Sheet.allCases)
    func itShowsInFrontOfEverySheet(sheet: ContentView.Sheet?) async throws {
        defer { window.isHidden = true }
        try await show(sheet)
        #expect(alert == nil)
        player.isShowingAudioAlert = true
        #expect(try await eventually { alert?.title == "Audio couldn’t start" })
        #expect(alert?.message == "A phone call or another app may be using it." && alert?.actions.map(\.title) == ["OK"])
        try await Task.sleep(for: .milliseconds(700))
        // Playing started after all.
        player.isShowingAudioAlert = false
        #expect(try await eventually { alert == nil })
        #expect(try await eventually { (window.rootViewController?.presentedViewController != nil) == (sheet != nil) }, "Only the sheet stays")
    }

    /// Audio fails while a sheet is closing.
    @Test func aClosingSheetDoesNotLoseIt() async throws {
        defer { window.isHidden = true }
        try await show(.timer)
        window.rootViewController?.dismiss(animated: true)
        player.isShowingAudioAlert = true
        #expect(try await eventually { alert?.title == "Audio couldn’t start" })
        try await Task.sleep(for: .milliseconds(700))
        #expect(alert != nil && player.isShowingAudioAlert)
    }

    /// Audio fails while another alert is open.
    @Test func anotherAlertDoesNotLoseIt() async throws {
        defer { window.isHidden = true }
        try await show(.timer)
        player.isShowingHealthAlert = true
        try #require(await eventually { alert?.title == "Can’t save to Apple Health" })
        try await Task.sleep(for: .milliseconds(700))
        player.isShowingAudioAlert = true
        try await Task.sleep(for: .milliseconds(700))
        player.isShowingHealthAlert = false
        #expect(try await eventually { alert?.title == "Audio couldn’t start" })
        #expect(player.isShowingAudioAlert)
    }
}
