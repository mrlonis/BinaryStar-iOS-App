//
//  HealthStore.swift
//  BinaryStar
//

import HealthKit

/// Saves listening time to Apple Health, as Mindful Minutes. It never reads anything.
protocol MindfulMinutesStore {
    var permission: HealthPermission { get }
    /// Shows iOS's permission sheet the first time. Returning normally doesn't
    /// mean that saving is allowed, so check `permission` afterward.
    func requestPermission() async throws
    /// - Parameter end: Must not be before `start`, or the app crashes.
    func save(from start: Date, to end: Date) async throws
}

enum HealthPermission {
    case notDetermined, denied, allowed
}

/// The real Health store.
final class HealthStore: MindfulMinutesStore {
    private let type = HKCategoryType(.mindfulSession)
    /// Not created until it's needed, so that nothing touches Health while the switch is off.
    private lazy var store = HKHealthStore()

    /// Nil on a device without Health.
    init?() {
        guard HKHealthStore.isHealthDataAvailable() else { return nil }
    }

    var permission: HealthPermission {
        switch store.authorizationStatus(for: type) {
        case .sharingAuthorized: .allowed
        case .sharingDenied: .denied
        case .notDetermined: .notDetermined
        @unknown default: .denied
        }
    }

    func requestPermission() async throws {
        try await store.requestAuthorization(toShare: [type], read: [])
    }

    func save(from start: Date, to end: Date) async throws {
        // Reading the limit when there isn't one crashes, and so does going over it.
        if type.isMaximumDurationRestricted, end.timeIntervalSince(start) > type.maximumAllowedDuration { return }
        try await store.save(HKCategorySample(
            type: type,
            value: HKCategoryValue.notApplicable.rawValue,
            start: start,
            end: end
        ))
    }
}
