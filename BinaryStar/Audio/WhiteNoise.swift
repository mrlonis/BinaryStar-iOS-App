//
//  WhiteNoise.swift
//  BinaryStar
//

import Darwin

/// Random numbers, and so also white noise: equal energy at every frequency,
/// which sounds like an even hiss. Every other sound is made by filtering this.
///
/// An inline xorshift64* generator. The system generator isn't safe to call on
/// the audio thread.
nonisolated struct WhiteNoise {
    private var state: UInt64

    /// Different seeds give unrelated noise. The seed must not be zero.
    init(seed: UInt64) {
        precondition(seed != 0, "xorshift never leaves zero")
        state = seed
    }

    /// From -1 to 1, evenly spread.
    mutating func next() -> Double {
        Double(Int64(bitPattern: nextBits())) * 0x1p-63
    }

    mutating func next(in range: ClosedRange<Double>) -> Double {
        // The top 53 bits, which is as many as a Double can hold.
        let position = Double(nextBits() >> 11) * 0x1p-53
        return range.lowerBound + position * (range.upperBound - range.lowerBound)
    }

    private mutating func nextBits() -> UInt64 {
        state ^= state >> 12
        state ^= state << 25
        state ^= state >> 27
        return state &* 0x2545_F491_4F6C_DD1D
    }
}

/// Turns one starting number into many unrelated seeds (the SplitMix64 generator).
nonisolated struct SeedSequence {
    private var state: UInt64

    init(_ start: UInt64) {
        state = start
    }

    /// Never zero, and never the same twice.
    mutating func next() -> UInt64 {
        while true {
            state &+= 0x9E37_79B9_7F4A_7C15
            var seed = state
            seed = (seed ^ (seed >> 30)) &* 0xBF58_476D_1CE4_E5B9
            seed = (seed ^ (seed >> 27)) &* 0x94D0_49BB_1331_11EB
            seed ^= seed >> 31
            if seed != 0 { return seed }
        }
    }
}

/// How far a simple low-pass filter moves toward its input with each sample.
///
/// The filter is `output += amount * (input - output)`. It follows slow changes
/// and smooths out fast ones, so sounds above `frequency` become quieter.
/// Subtracting its output from its input does the opposite.
nonisolated func lowPassAmount(_ frequency: Double, sampleRate: Double) -> Double {
    1 - exp(-2 * .pi * frequency / sampleRate)
}
