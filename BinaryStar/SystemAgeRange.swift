//
//  SystemAgeRange.swift
//  BinaryStar
//

import DeclaredAgeRange
import SwiftUI

/// Apple's age range service.
@available(iOS 26.2, *)
struct SystemAgeRange: AgeRangeService {
    let action: DeclaredAgeRangeAction

    var isRequired: Bool {
        get async throws { try await DeclaredAgeRange.AgeRangeService.shared.isEligibleForAgeFeatures }
    }

    func request() async throws {
        do {
            _ = try await action(ageGates: 18)
        } catch where Self.isAnswer(error) {
            // They said no, so don't ask again.
        }
    }

    /// Whether an error from a request means that the person chose not to share.
    /// Anything else, such as no network, is worth another try.
    static func isAnswer(_ error: any Error) -> Bool {
        guard let error = error as? DeclaredAgeRange.AgeRangeService.Error else { return false }
        if #available(iOS 27, *), error == .declinedOnboarding { return true }
        return error == .notAvailable
    }
}

/// Lets the views inside it use Apple's service. Only the app itself has this,
/// so that no test or preview can show Apple's sheet.
struct SystemAgeRangeProvider: ViewModifier {
    /// The unit tests run inside the app.
    static var isInUnitTests: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    }

    func body(content: Content) -> some View {
        if #available(iOS 26.2, *), !Self.isInUnitTests {
            content.modifier(Provider())
        } else {
            content
        }
    }

    @available(iOS 26.2, *)
    private struct Provider: ViewModifier {
        @Environment(\.requestAgeRange) private var requestAgeRange

        func body(content: Content) -> some View {
            content.environment(\.ageRangeService, SystemAgeRange(action: requestAgeRange))
        }
    }
}
