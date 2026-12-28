//
//  AgeCheckTests.swift
//  BinaryStarTests
//

import DeclaredAgeRange
import SwiftUI
import Testing
import UIKit
@testable import BinaryStar

/// Stands in for Apple's service, so that no test can show its sheet.
final class FakeAgeRange: BinaryStar.AgeRangeService {
    struct Failure: Error {}

    var required: Result<Bool, any Error>
    /// Shared and declined look the same to the app, because the answer is dropped.
    var answer: Result<Void, any Error> = .success(())
    /// Keeps the check, or iOS's sheet, waiting until it's set to false.
    var holdsCheck = false
    var holdsRequest = false
    private(set) var checkCount = 0
    private(set) var requestCount = 0

    init(required: Result<Bool, any Error>) {
        self.required = required
    }

    var isRequired: Bool {
        get async throws {
            checkCount += 1
            while holdsCheck { try await Task.sleep(for: .milliseconds(10)) }
            return try required.get()
        }
    }

    func request() async throws {
        requestCount += 1
        while holdsRequest { try await Task.sleep(for: .milliseconds(10)) }
        try answer.get()
    }
}

@MainActor
@Suite(.serialized)
struct AgeCheckTests {
    private let name = "AgeCheckTests-\(UUID().uuidString)"
    private let defaults: UserDefaults

    init() throws {
        defaults = try #require(UserDefaults(suiteName: name))
    }

    /// Everything that the app stored.
    private var stored: [String: Any] { defaults.persistentDomain(forName: name) ?? [:] }

    /// A new launch on the same install.
    @discardableResult
    private func launch(_ service: FakeAgeRange?) async -> AgeCheck {
        let check = AgeCheck(defaults: defaults)
        await check.update(canAsk: true, service: service)
        // Coming back to the app later never asks again.
        await check.update(canAsk: false, service: service)
        await check.update(canAsk: true, service: service)
        #expect(!check.isAsking)
        return check
    }

    private func eventually(_ condition: () -> Bool) async throws -> Bool {
        for _ in 0..<250 where !condition() { try await Task.sleep(for: .milliseconds(20)) }
        return condition()
    }

    @Test func whereNoLawAppliesNothingIsRequestedOrStored() async {
        let service = FakeAgeRange(required: .success(false))
        await launch(service)
        #expect(service.checkCount == 1 && service.requestCount == 0)
        #expect(stored.isEmpty)

        // The person has moved.
        service.required = .success(true)
        await launch(service)
        #expect(service.checkCount == 2 && service.requestCount == 1)
    }

    /// Also after declining, which the service reports as an answer too.
    @Test func anyAnswerIsTheLast() async {
        let service = FakeAgeRange(required: .success(true))
        await launch(service)
        #expect(service.checkCount == 1 && service.requestCount == 1)
        #expect(stored.count == 1 && stored[AgeCheck.requestedKey] as? Bool == true, "Only that it asked is stored")

        await launch(service)
        #expect(service.checkCount == 1 && service.requestCount == 1)
    }

    @Test func afterAnErrorItTriesAgainAtTheNextLaunch() async {
        let service = FakeAgeRange(required: .failure(FakeAgeRange.Failure()))
        await launch(service)
        #expect(service.checkCount == 1 && service.requestCount == 0)
        #expect(stored.isEmpty)

        service.required = .success(true)
        service.answer = .failure(FakeAgeRange.Failure())
        await launch(service)
        #expect(service.checkCount == 2 && service.requestCount == 1)
        #expect(stored.isEmpty)

        service.answer = .success(())
        await launch(service)
        #expect(service.checkCount == 3 && service.requestCount == 2)
        #expect(stored.count == 1)
    }

    @Test func withoutTheServiceNothingHappens() async {
        await launch(nil)
        #expect(stored.isEmpty)
    }

    /// The unit tests run inside the real app, which must not ask either.
    @Test func theAppKnowsThatItIsBeingTested() {
        #expect(SystemAgeRangeProvider.isInUnitTests)
    }

    /// Only looks at Apple's errors, and never calls its service.
    @available(iOS 26.2, *)
    @Test func onlyARefusalCountsAsAnAnswer() {
        #expect(SystemAgeRange.isAnswer(DeclaredAgeRange.AgeRangeService.Error.notAvailable))
        #expect(!SystemAgeRange.isAnswer(DeclaredAgeRange.AgeRangeService.Error.invalidRequest))
        #expect(!SystemAgeRange.isAnswer(CancellationError()))
        if #available(iOS 27, *) {
            #expect(SystemAgeRange.isAnswer(DeclaredAgeRange.AgeRangeService.Error.declinedOnboarding))
            #expect(!SystemAgeRange.isAnswer(DeclaredAgeRange.AgeRangeService.Error.network))
            #expect(!SystemAgeRange.isAnswer(DeclaredAgeRange.AgeRangeService.Error.invalidAccount))
        }
    }

    // MARK: - On the main screen

    private func screen(
        _ service: FakeAgeRange, player: Player, check: AgeCheck, sheet: ContentView.Sheet? = nil, phase: ScenePhase = .active
    ) throws -> UIWindow {
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(
            rootView: ContentView(player: player, favorites: Favorites(defaults: defaults), ageCheck: check, openSheet: sheet)
                .environment(\.ageRangeService, service)
                .environment(\.scenePhase, phase)
        )
        window.isHidden = false
        return window
    }

    @Test func itWaitsForAnOpenSheetToClose() async throws {
        let service = FakeAgeRange(required: .success(true))
        let player = Player(defaults: defaults, health: FakeHealth())
        let window = try screen(service, player: player, check: AgeCheck(defaults: defaults), sheet: .timer)
        defer { window.isHidden = true }
        try #require(await eventually { window.rootViewController?.presentedViewController != nil })
        try await Task.sleep(for: .seconds(1))
        #expect(service.requestCount == 0)

        window.rootViewController?.dismiss(animated: true)
        #expect(try await eventually { service.requestCount == 1 })
    }

    /// A sheet opens while iOS is still checking whether a law applies.
    @Test func aSheetThatOpensMeanwhileComesFirst() async {
        let service = FakeAgeRange(required: .success(true))
        service.holdsCheck = true
        let check = AgeCheck(defaults: defaults)
        async let checking: Void = check.update(canAsk: true, service: service)
        while service.checkCount == 0 { await Task.yield() }
        await check.update(canAsk: false, service: service)
        service.holdsCheck = false
        await checking
        #expect(service.requestCount == 0)

        await check.update(canAsk: true, service: service)
        #expect(service.checkCount == 1 && service.requestCount == 1)
    }

    /// As when Siri starts the app.
    @Test func itNeverAsksInTheBackground() async throws {
        let service = FakeAgeRange(required: .success(true))
        let player = Player(defaults: defaults, health: FakeHealth())
        let window = try screen(service, player: player, check: AgeCheck(defaults: defaults), phase: .background)
        defer { window.isHidden = true }
        try await Task.sleep(for: .seconds(1))
        #expect(service.checkCount == 0 && service.requestCount == 0)
    }

    /// Audio fails while iOS's sheet is in front.
    @Test func theAudioAlertWaitsForTheAnswer() async throws {
        let service = FakeAgeRange(required: .success(true))
        service.holdsRequest = true
        let player = Player(defaults: defaults, health: FakeHealth())
        let check = AgeCheck(defaults: defaults)
        let window = try screen(service, player: player, check: check)
        defer { window.isHidden = true }
        try #require(await eventually { check.isAsking })

        player.isShowingAudioAlert = true
        try await Task.sleep(for: .seconds(1))
        #expect(window.rootViewController?.presentedViewController == nil)

        service.holdsRequest = false
        #expect(try await eventually {
            (window.rootViewController?.presentedViewController as? UIAlertController)?.title == "Audio couldn’t start"
        })
        #expect(player.isShowingAudioAlert)
    }
}
