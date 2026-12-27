//
//  TimerSheetTests.swift
//  BinaryStarTests
//

import SwiftUI
import Testing
import UIKit
@testable import BinaryStar

@MainActor
private func size(_ view: some View, width: Double, at size: DynamicTypeSize) -> CGSize {
    UIHostingController(rootView: view.dynamicTypeSize(size)).sizeThatFits(in: CGSize(width: width, height: 10_000))
}

@MainActor
private func emptyPlayer(health: FakeHealth = FakeHealth()) throws -> Player {
    Player(defaults: try #require(UserDefaults(suiteName: "TimerSheetTests-\(UUID().uuidString)")), health: health)
}

@MainActor
struct TimerRowTests {
    /// The row as it was when a menu chose the length.
    private struct OldRow: View {
        let minutes: Int
        @Environment(\.dynamicTypeSize) private var dynamicTypeSize

        var body: some View {
            let layout = dynamicTypeSize >= .xxLarge
                ? AnyLayout(VStackLayout(alignment: .leading))
                : AnyLayout(HStackLayout())
            layout {
                Text("Timer").font(.subheadline).frame(maxWidth: .infinity, alignment: .leading)
                Picker("Timer", selection: .constant(minutes)) { Text("\(minutes) min").tag(minutes) }
                    .pickerStyle(.menu)
            }
        }
    }

    /// The iPhone SE has almost no height to spare, and there it's exactly the same.
    /// With three pixels to a point, the picker rounds its text up by one of them.
    @Test(arguments: DynamicTypeSize.allCases.filter { !$0.isAccessibilitySize })
    func theRowIsAsTallAsItWas(textSize: DynamicTypeSize) throws {
        let player = try emptyPlayer()
        let expected = size(OldRow(minutes: 0), width: 327, at: textSize).height
        #expect(expected > 30)
        let scale = UIScreen.main.scale
        func isAsTall(_ height: CGFloat) -> Bool {
            (scale == 2 ? -0.01...0.01 : -1 / scale - 0.01...0.01).contains(height - expected)
        }
        #expect(isAsTall(size(TimerControl(player: player) {}, width: 327, at: textSize).height))

        // With a timer, there's text 8 points below it.
        for minutes in [10, 480] {
            player.settings.timerMinutes = minutes
            let text = Text(player.settings.sessionExplanation).font(.footnote)
            let whole = size(TimerControl(player: player) {}, width: 327, at: textSize).height
            #expect(isAsTall(whole - 8 - size(text, width: 327, at: textSize).height))
        }
    }
}

@MainActor
struct ChoiceGridTests {
    private func grid(_ widths: [Double], height: Double = 44) -> some View {
        ChoiceGrid {
            ForEach(widths.indices, id: \.self) { index in
                Color.clear.frame(minWidth: widths[index], maxWidth: .infinity, minHeight: height, maxHeight: height)
            }
        }
    }

    /// Three gaps of 8 points leave four columns of 74.
    @Test(arguments: [(74.0, 2), (75, 3), (101, 3), (102, 4), (156, 4), (157, 7), (900, 7)])
    func itHasAsManyColumnsAsFit(widest: Double, rows: Int) {
        let height = size(grid([10, 10, 10, 10, 10, 10, widest]), width: 320, at: .large).height
        #expect(abs(height - (Double(rows) * 52 - 8)) < 0.01)
    }
}

/// The real sheets, in a window, with a stand-in for Apple Health.
@MainActor
@Suite(.serialized)
struct HealthSwitchTests {
    private func switches(in view: UIView) -> [UISwitch] {
        (view as? UISwitch).map { [$0] } ?? view.subviews.flatMap(switches)
    }

    /// iOS moves a switch as soon as it's tapped. If the answer is no, the setting
    /// never changes, and that alone wouldn't move the switch back.
    @Test(arguments: ["Timer", "Settings"], [HealthPermission.denied, .notDetermined, .allowed])
    func theSwitchShowsTheAnswer(sheet: String, answer: HealthPermission) async throws {
        let health = FakeHealth()
        health.answer = answer
        let player = try emptyPlayer(health: health)
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        // Tall enough to show the whole sheet, because a list only makes the rows on the screen.
        window.frame = CGRect(x: 0, y: 0, width: 375, height: 1_400)
        window.rootViewController = sheet == "Timer"
            ? UIHostingController(rootView: TimerSheet(player: player))
            : UIHostingController(rootView: SettingsSheet(player: player))
        window.isHidden = false
        defer { window.isHidden = true }

        func eventually(_ condition: () -> Bool) async throws -> Bool {
            for _ in 0..<100 where !condition() { try await Task.sleep(for: .milliseconds(20)) }
            return condition()
        }
        let count = sheet == "Timer" ? 4 : 1
        try #require(await eventually { switches(in: window).count == count })
        // The lowest one.
        let control = try #require(switches(in: window).max { $0.convert($0.bounds, to: nil).minY < $1.convert($1.bounds, to: nil).minY })
        #expect(!control.isOn && control.isEnabled)
        control.setOn(true, animated: false)
        control.sendActions(for: .valueChanged)

        let isAllowed = answer == .allowed
        #expect(try await eventually { health.requestCount == 1 && player.settings.savesToHealth == isAllowed && control.isOn == isAllowed })
        try await Task.sleep(for: .milliseconds(300))
        #expect(control.isOn == isAllowed && player.settings.savesToHealth == isAllowed)
        #expect(player.isShowingHealthAlert == !isAllowed)
    }
}
