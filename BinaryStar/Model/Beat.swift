//
//  Beat.swift
//  BinaryStar
//

/// The pulse a listener perceives from the difference between the ears.
nonisolated struct Beat: Equatable, Sendable {
    /// In Hz, to one decimal place. Rounding also keeps tiny floating-point
    /// errors from putting a value like 4 Hz on the wrong side of a boundary.
    let frequency: Double

    init(left: Double, right: Double) {
        frequency = (abs(right - left) * 10).rounded() / 10
    }

    /// The name of the brainwave range at this frequency. These are names, not
    /// claims about what listening does.
    var label: String {
        switch frequency {
        case 0: "No beat"
        case ..<4: "Delta · Deep sleep"
        case ..<8: "Theta · Deep meditation"
        case ..<13: "Alpha · Relaxed"
        case ...30: "Beta · Alert"
        default: "Too far apart for a clear beat"
        }
    }
}
