//
//  BellSound.swift
//  BinaryStar
//

import Synchronization

/// The bell at the start and end of timed sessions, in menu order. `Bell` has
/// what each one is made of.
///
/// The numbers are stored in settings, so they can't change once the app has been
/// released. The singing bowl is 0 because a missing setting reads as 0.
nonisolated enum BellSound: UInt8, Sendable, CaseIterable, AtomicRepresentable {
    case singingBowl = 0
    case templeBell = 1
    case chime = 2

    var name: String {
        switch self {
        case .singingBowl: "Singing bowl"
        case .templeBell: "Temple bell"
        case .chime: "Chime"
        }
    }
}
