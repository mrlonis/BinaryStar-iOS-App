//
//  WaveTraces.swift
//  BinaryStar
//

import Foundation

/// The shapes in the wave display, worked out from the frequencies alone.
/// Positions run from 0 at the left edge to 1 at the right.
nonisolated struct WaveTraces: Equatable, Sendable {
    /// How much time each ear's trace covers. At 40 Hz that's one cycle, and at 1,000 Hz it's 25.
    static let toneWindow = 0.025
    /// How far the traces move, in screen widths per second. It never depends
    /// on the beat. It's slow enough that no point on the screen changes three
    /// times a second, the usual limit for photosensitive safety.
    static let scrollSpeed = 0.02
    /// Swells packed closer than this can't be drawn clearly, so they blend into a steady band.
    static let maximumSwells = 60.0
    /// The wave drawn inside the swells. It's stylized, because the hundreds of
    /// real cycles in one second would look like noise.
    static let innerCycles = 72.0

    let leftCycles: Double
    let rightCycles: Double
    /// Swells across the combined trace, which covers one second.
    let swells: Double

    init(left: Double, right: Double) {
        leftCycles = left * Self.toneWindow
        rightCycles = right * Self.toneWindow
        swells = abs(right - left)
    }

    /// Describes the combined trace for VoiceOver.
    var spokenSummary: String {
        switch swells {
        case ..<0.05: "A steady band with no swells"
        case Self.maximumSwells...: "The swells are too close together to show"
        default: "\(Frequency.text(swells)) swells in one second"
        }
    }

    /// The height of a trace with this many cycles, from -1 to 1.
    static func wave(at position: Double, cycles: Double, phase: Double) -> Double {
        sin(2 * .pi * (cycles * position + phase))
    }

    /// The height of the combined trace's swells, from 0 to 1.
    func envelope(at position: Double, phase: Double) -> Double {
        let dip = 0.5 + 0.5 * cos(2 * .pi * (swells * position + phase))
        return 1 - swellDepth * dip
    }

    /// 1 for full swells and 0 for a steady band. It fades between them, so
    /// that crossing either limit doesn't make the picture jump.
    private var swellDepth: Double {
        let appearing = swells / 0.5
        let blending = (Self.maximumSwells - swells) / 15
        return max(0, min(1, appearing, blending))
    }
}

/// How far each trace has scrolled, in cycles.
///
/// This adds up small movements, like the audio code does with its phase, so
/// that changing a frequency never makes a trace leap sideways.
nonisolated struct WaveScroll: Equatable, Sendable {
    private(set) var left = 0.0
    private(set) var right = 0.0
    private(set) var swells = 0.0
    private(set) var inner = 0.0

    mutating func advance(by seconds: Double, showing traces: WaveTraces) {
        let distance = WaveTraces.scrollSpeed * seconds
        func move(_ phase: inout Double, cycles: Double) {
            phase = (phase + cycles * distance).truncatingRemainder(dividingBy: 1)
        }
        move(&left, cycles: traces.leftCycles)
        move(&right, cycles: traces.rightCycles)
        move(&swells, cycles: traces.swells)
        move(&inner, cycles: WaveTraces.innerCycles)
    }
}
