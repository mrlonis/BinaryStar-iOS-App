//
//  NoiseType.swift
//  BinaryStar
//

import Synchronization

/// The sound behind the tones. The cases are in the order the menu shows them.
///
/// The numbers are stored in settings and favorites, so they must never change.
/// Pink is 0 because a missing setting reads as 0.
nonisolated enum NoiseType: UInt8, Sendable, CaseIterable, Codable, AtomicRepresentable {
    case white = 1
    case pink = 0
    case brown = 2
    case oceanSwells = 3
    case oceanSurf = 4

    /// Such as "Pink noise".
    var name: String {
        switch self {
        case .white: "White noise"
        case .pink: "Pink noise"
        case .brown: "Brown noise"
        case .oceanSwells: "Ocean swells"
        case .oceanSurf: "Ocean surf"
        }
    }

    /// For the favorites list, such as "Pink".
    var shortName: String {
        switch self {
        case .white: "White"
        case .pink: "Pink"
        case .brown: "Brown"
        case .oceanSwells, .oceanSurf: name
        }
    }

    /// What to multiply the generated sound by at 100%.
    ///
    /// Chosen by ear, so that all five seem about equally loud and one slider
    /// works for all of them. They aren't meant to give equal measured levels.
    var level: Double {
        switch self {
        case .white: 0.145
        case .pink: BinauralGenerator.noiseLevel
        case .brown: 4.39
        case .oceanSwells: 0.3
        case .oceanSurf: 0.245
        }
    }
}
