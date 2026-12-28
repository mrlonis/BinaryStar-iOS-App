//
//  AgeCheck.swift
//  BinaryStar
//

import Observation
import SwiftUI

/// Asks for the person's age range. The answer never leaves it, because the app
/// works the same at every age.
protocol AgeRangeService {
    /// Whether a law requires the app to ask this person.
    var isRequired: Bool { get async throws }
    /// Returns once there's an answer, whether they shared it or not.
    func request() async throws
}

extension EnvironmentValues {
    /// Nil where the app must not ask: before iOS 26.2, and in tests and previews.
    @Entry var ageRangeService: (any AgeRangeService)?
}

/// Requests an age range where a law requires it, once on each install.
@Observable
final class AgeCheck {
    private enum Stage {
        case notStarted, checking, required, finished
    }

    static let requestedKey = "hasRequestedAgeRange"

    /// Whether iOS may be showing its own sheet. The app can't show an alert from
    /// behind it.
    private(set) var isAsking = false

    /// Whether nothing is in front of the main screen.
    @ObservationIgnored private var canAsk = false
    @ObservationIgnored private var stage: Stage
    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        stage = defaults.bool(forKey: Self.requestedKey) ? .finished : .notStarted
    }

    /// Call this whenever `canAsk` changes. After an error, or when nothing is
    /// required, it does nothing more until the next launch.
    func update(canAsk: Bool, service: (any AgeRangeService)?) async {
        self.canAsk = canAsk
        guard canAsk, let service else { return }
        if stage == .notStarted {
            stage = .checking
            stage = (try? await service.isRequired) == true ? .required : .finished
        }
        // A sheet may have opened meanwhile. If so, this goes on after it closes.
        guard stage == .required, self.canAsk else { return }
        stage = .finished
        isAsking = true
        if (try? await service.request()) != nil {
            defaults.set(true, forKey: Self.requestedKey)
        }
        // An alert shown while iOS's sheet is still closing would get lost.
        try? await Task.sleep(for: .seconds(1))
        isAsking = false
    }
}

extension View {
    func ageCheck(_ check: AgeCheck, canAsk: Bool) -> some View {
        modifier(AgeCheckModifier(check: check, canAsk: canAsk))
    }
}

private struct AgeCheckModifier: ViewModifier {
    let check: AgeCheck
    let canAsk: Bool

    @Environment(\.ageRangeService) private var service

    func body(content: Content) -> some View {
        // Not `task(id:)`, which would cancel the request when iOS's own sheet
        // makes the app inactive.
        content.onChange(of: canAsk, initial: true) {
            Task { await check.update(canAsk: canAsk, service: service) }
        }
    }
}
