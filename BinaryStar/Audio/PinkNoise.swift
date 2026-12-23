//
//  PinkNoise.swift
//  BinaryStar
//

/// Pink noise with an average (RMS) level of 1.
///
/// White noise has equal energy at every frequency and sounds like harsh hiss.
/// Pink noise falls by 3 dB per octave, which sounds softer, closer to rain.
/// This is Paul Kellet's well-known filter: white noise summed through several
/// smoothing stages that together approximate that slope.
nonisolated struct PinkNoise {
    private var random: UInt64
    private var b0 = 0.0
    private var b1 = 0.0
    private var b2 = 0.0
    private var b3 = 0.0
    private var b4 = 0.0
    private var b5 = 0.0
    private var b6 = 0.0

    /// Different seeds give unrelated noise. The seed must not be zero.
    init(seed: UInt64) {
        precondition(seed != 0, "xorshift never leaves zero")
        random = seed
    }

    mutating func next() -> Double {
        let white = nextWhite()
        b0 = 0.99886 * b0 + white * 0.0555179
        b1 = 0.99332 * b1 + white * 0.0750759
        b2 = 0.96900 * b2 + white * 0.1538520
        b3 = 0.86650 * b3 + white * 0.3104856
        b4 = 0.55000 * b4 + white * 0.5329522
        b5 = -0.7616 * b5 - white * 0.0168980
        let pink = b0 + b1 + b2 + b3 + b4 + b5 + b6 + white * 0.5362
        b6 = white * 0.115926
        // The filter's own RMS level is 1.76238, so this scales it to 1.
        return pink * 0.5674153
    }

    /// Uniform white noise from -1 to 1, from an inline xorshift64* generator.
    /// The system generator isn't safe to call on the audio thread.
    private mutating func nextWhite() -> Double {
        random ^= random >> 12
        random ^= random << 25
        random ^= random >> 27
        let bits = Int64(bitPattern: random &* 0x2545_F491_4F6C_DD1D)
        return Double(bits) * 0x1p-63
    }
}
