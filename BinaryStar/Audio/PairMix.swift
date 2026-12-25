//
//  PairMix.swift
//  BinaryStar
//

/// How loud each pair of tones is while the second and third fade in and out.
///
/// All the pairs share the level that one pair has by itself. Each extra pair
/// has a weight from 0 (off) to 1 (on), and the first pair's weight is always 1.
/// A tone gets its weight's part of the total, so in each ear the levels always
/// add up to the same amount, even partway through a fade.
nonisolated struct PairMix {
    // Separate properties, because an array could allocate on the audio thread.
    private(set) var second: Fade
    private(set) var third: Fade

    /// The peak level of a tone from each pair.
    struct Levels {
        let first: Double
        let second: Double
        let third: Double
    }

    /// Starts with only the first pair.
    init(sampleRate: Double) {
        let fade = Fade(length: max(1, Int(BinauralGenerator.pairFadeDuration * sampleRate)))
        second = fade
        third = fade
    }

    var levels: Levels {
        let share = BinauralGenerator.toneLevel / (1 + second.weight + third.weight)
        return Levels(first: share, second: share * second.weight, third: share * third.weight)
    }

    mutating func jump(second isSecondOn: Bool, third isThirdOn: Bool) {
        second.jump(isOn: isSecondOn)
        third.jump(isOn: isThirdOn)
    }

    /// Moves one sample closer to having these pairs on.
    mutating func move(second isSecondOn: Bool, third isThirdOn: Bool) {
        second.move(isOn: isSecondOn)
        third.move(isOn: isThirdOn)
    }

    /// One extra pair's place in its fade.
    struct Fade {
        /// Counted in samples, so that it lands exactly on 0 and 1. A new choice
        /// partway carries on from here, so the weight never jumps.
        private var position = 0
        private let length: Int
        private(set) var weight = 0.0

        fileprivate init(length: Int) {
            self.length = length
        }

        fileprivate mutating func jump(isOn: Bool) {
            position = isOn ? length : 0
            weight = isOn ? 1 : 0
        }

        fileprivate mutating func move(isOn: Bool) {
            let next = isOn ? min(length, position + 1) : max(0, position - 1)
            guard next != position else { return }
            position = next
            weight = sCurve(Double(next) / Double(length))
        }
    }
}

/// Goes from 0 to 1, starting and finishing gently.
nonisolated func sCurve(_ position: Double) -> Double {
    position * position * (3 - 2 * position)
}
