//
//  MindfulMinutesTests.swift
//  BinaryStarTests
//

import Foundation
import Testing
@testable import BinaryStar

/// Stands in for Apple Health, so that tests never touch the real one.
@MainActor
final class FakeHealth: MindfulMinutesStore {
    var permission: HealthPermission
    /// What the person chooses on the permission sheet.
    var answer = HealthPermission.allowed
    var requestError: (any Error)?
    private(set) var requestCount = 0
    private(set) var saved: [DateInterval] = []

    init(permission: HealthPermission = .notDetermined) {
        self.permission = permission
    }

    func requestPermission() async throws {
        requestCount += 1
        if let requestError { throw requestError }
        // iOS asks only once.
        if permission == .notDetermined { permission = answer }
    }

    func save(from start: Date, to end: Date) async throws {
        saved.append(DateInterval(start: start, end: end))
    }
}

@MainActor
struct MindfulMinutesTests {
    private let defaults: UserDefaults
    private let health = FakeHealth()

    init() throws {
        let name = "MindfulMinutesTests-\(UUID())"
        defaults = try #require(UserDefaults(suiteName: name))
        defaults.removePersistentDomain(forName: name)
    }

    @Test func theSwitchStartsOffAndIsRemembered() async {
        let player = Player(defaults: defaults, health: health)
        #expect(!player.settings.savesToHealth && player.canSaveToHealth)
        #expect(health.requestCount == 0)

        await player.setSavesToHealth(true)
        let relaunched = Player(defaults: defaults, health: health)
        #expect(relaunched.settings.savesToHealth)
        #expect(health.requestCount == 1, "Only turning it on asks")

        await relaunched.setSavesToHealth(false)
        #expect(!Player(defaults: defaults, health: health).settings.savesToHealth)
        #expect(health.requestCount == 1 && !relaunched.isShowingHealthAlert)
    }

    @Test func itGoesOnWhenAllowed() async {
        let player = Player(defaults: defaults, health: health)
        await player.setSavesToHealth(true)
        #expect(player.settings.savesToHealth && !player.isShowingHealthAlert)
    }

    /// Closing the sheet without an answer leaves the permission undetermined.
    @Test(arguments: [HealthPermission.denied, .notDetermined])
    func itStaysOffWhenNotAllowed(answer: HealthPermission) async {
        health.answer = answer
        let player = Player(defaults: defaults, health: health)
        await player.setSavesToHealth(true)
        #expect(!player.settings.savesToHealth && player.isShowingHealthAlert)
    }

    @Test func itStaysOffWhenAskingFails() async {
        health.requestError = CocoaError(.featureUnsupported)
        let player = Player(defaults: defaults, health: health)
        await player.setSavesToHealth(true)
        #expect(!player.settings.savesToHealth && player.isShowingHealthAlert)
    }

    @Test func itGoesOffWhenThePermissionIsTakenAway() async {
        let player = Player(defaults: defaults, health: health)
        await player.setSavesToHealth(true)
        // `ContentView` calls this whenever the app becomes active.
        player.refreshHealthPermission()
        #expect(player.settings.savesToHealth)

        health.permission = .denied
        player.refreshHealthPermission()
        #expect(!player.settings.savesToHealth && !player.isShowingHealthAlert)
        #expect(health.requestCount == 1)
    }

    @Test func thereIsNoSwitchWithoutHealth() {
        #expect(!Player(defaults: defaults, health: nil).canSaveToHealth)
    }
}
