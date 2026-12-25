//
//  BrownNoise.swift
//  BinaryStar
//

/// Brown noise: falls by 6 dB per octave, twice as steeply as pink, which
/// sounds like a low rumble.
///
/// The slope starts at 70 Hz. Below about 30 Hz the noise is thinned out,
/// because that would use up headroom without being heard.
nonisolated struct BrownNoise {
    private var white: WhiteNoise
    private var low = 0.0
    private var deep = 0.0
    private let lowAmount: Double
    private let deepAmount: Double

    init(seed: UInt64, sampleRate: Double) {
        white = WhiteNoise(seed: seed)
        lowAmount = lowPassAmount(70, sampleRate: sampleRate)
        deepAmount = lowPassAmount(30, sampleRate: sampleRate)
    }

    mutating func next() -> Double {
        low += lowAmount * (white.next() - low)
        deep += deepAmount * (low - deep)
        return low - deep
    }
}
