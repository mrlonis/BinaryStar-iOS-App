//
//  Bell.swift
//  BinaryStar
//

import Darwin

/// One strike of a bell, generated a sample at a time.
///
/// A bell is a few pure tones, called partials, struck together. The high ones die
/// away sooner, which is what makes it sound like a bell. Both ears get the same one.
///
/// Used on the audio thread, so there are no arrays: each value has a place for
/// every partial instead.
nonisolated struct Bell {
    // Computed rather than stored, for the reason given in BinauralGenerator.

    /// Seconds from the strike until it's completely silent.
    static var duration: Double { 12 }
    /// The last part, where what's left fades to nothing.
    static var tailDuration: Double { 2 }
    /// How long it takes to go quiet when it's told to.
    static var releaseDuration: Double { 0.5 }

    /// False before a strike and once it has died away.
    private(set) var isRinging = false

    // Each partial is like the hand of a clock that turns at the partial's speed
    // and gets a little shorter with every sample. The hand's height is the wave.
    // One multiplication turns and shortens it, with no `sin` or `pow`.
    private var across = SIMD8<Double>.zero
    private var height = SIMD8<Double>.zero
    private var turnAcross = SIMD8<Double>.zero
    private var turnHeight = SIMD8<Double>.zero

    private var attack = 0.0
    /// Samples since the strike.
    private var age = 0
    private let length: Int
    /// 1, or on its way down to 0 after `release`.
    private var releaseGain = 1.0
    private var isReleasing = false
    private let releaseStep: Double
    private let sampleRate: Double

    init(sampleRate: Double) {
        self.sampleRate = sampleRate
        length = Int((Self.duration * sampleRate).rounded())
        releaseStep = 1 / (Self.releaseDuration * sampleRate)
    }

    /// Starts from the beginning. This would cut off a bell that's still ringing.
    mutating func strike(_ sound: BellSound) {
        let recipe = sound.recipe
        attack = recipe.attack
        // Even with every partial at its highest, the sum can't pass `toneLevel`.
        across = recipe.strengths * (BinauralGenerator.toneLevel / recipe.strengths.sum())
        height = .zero
        for partial in 0..<SIMD8<Double>.scalarCount {
            let angle = 2 * .pi * recipe.base * recipe.multiples[partial] / sampleRate
            // Down by 60 dB, which is to a thousandth, after this many seconds.
            let decay = pow(10, -3 / (recipe.seconds[partial] * sampleRate))
            turnAcross[partial] = decay * cos(angle)
            turnHeight[partial] = decay * sin(angle)
        }
        age = 0
        releaseGain = 1
        isReleasing = false
        isRinging = true
    }

    /// Fades out from wherever it is now.
    mutating func release() {
        isReleasing = true
    }

    /// Ends it at once. This can click, unless nothing can be heard.
    mutating func stop() {
        isRinging = false
    }

    /// From -`toneLevel` to `toneLevel`. Only for a bell that's ringing.
    mutating func next() -> Double {
        let seconds = Double(age) / sampleRate
        var level = min(1, (Self.duration - seconds) / Self.tailDuration)
        if seconds < attack { level *= 0.5 - 0.5 * cos(.pi * seconds / attack) }
        if isReleasing {
            releaseGain = max(0, releaseGain - releaseStep)
            level *= releaseGain
        }
        let wave = height.sum()

        let newAcross = across * turnAcross - height * turnHeight
        height = across * turnHeight + height * turnAcross
        across = newAcross
        age += 1
        if age >= length || releaseGain == 0 { isRinging = false }
        return wave * level
    }
}

/// What a bell is made of. Unused places have a strength of 0.
private nonisolated struct BellRecipe {
    /// In Hz.
    let base: Double
    /// Seconds to reach full level after the strike.
    let attack: Double
    /// Each partial's frequency as a multiple of the base.
    let multiples: SIMD8<Double>
    let strengths: SIMD8<Double>
    /// How long each partial takes to fall by 60 dB.
    let seconds: SIMD8<Double>
}

private nonisolated extension BellSound {
    /// Chosen by ear.
    var recipe: BellRecipe {
        switch self {
        case .singingBowl:
            BellRecipe(
                base: 220, attack: 0.03,
                multiples: SIMD8(1, 2.77, 5.18, 8.1, 0, 0, 0, 0),
                strengths: SIMD8(1, 0.55, 0.22, 0.08, 0, 0, 0, 0),
                seconds: SIMD8(14, 9, 5, 2.5, 1, 1, 1, 1)
            )
        case .templeBell:
            BellRecipe(
                base: 392, attack: 0.008,
                multiples: SIMD8(0.5, 1, 1.19, 1.5, 2, 2.67, 4.07, 0),
                strengths: SIMD8(0.35, 1, 0.35, 0.25, 0.5, 0.2, 0.1, 0),
                seconds: SIMD8(13, 11, 7, 5, 5, 3, 1.6, 1)
            )
        case .chime:
            BellRecipe(
                base: 784, attack: 0.004,
                multiples: SIMD8(1, 2.756, 5.404, 0, 0, 0, 0, 0),
                strengths: SIMD8(1, 0.45, 0.18, 0, 0, 0, 0, 0),
                seconds: SIMD8(8, 4, 1.6, 1, 1, 1, 1, 1)
            )
        }
    }
}
