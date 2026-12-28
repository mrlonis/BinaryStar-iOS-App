//
//  SystemAgeRange.swift
//  BinaryStar
//

import DeclaredAgeRange
import SwiftUI

/// Apple's age range service.
@available(iOS 26.2, *)
private struct SystemAgeRange: AgeRangeService {
    let action: DeclaredAgeRangeAction

    var isRequired: Bool {
        get async throws { try await DeclaredAgeRange.AgeRangeService.shared.isEligibleForAgeFeatures }
    }

    func request() async throws {
        _ = try await action(ageGates: 18)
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
