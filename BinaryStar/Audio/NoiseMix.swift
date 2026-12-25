//
//  NoiseMix.swift
//  BinaryStar
//

import Darwin

/// How much of each sound is heard while one fades into another.
///
/// Each sound has a weight from 0 to 1. The chosen one rises and all the others
/// fall, at the same fixed rate and from wherever they are. So a new choice
/// partway through a fade never makes any of them jump.
nonisolated struct NoiseMix {
    // Separate properties, because an array could allocate on the audio thread.
    private(set) var white: Share
    private(set) var pink: Share
    private(set) var brown: Share
    private(set) var oceanSwells: Share
    private(set) var oceanSurf: Share
    /// How many samples one sound takes to fade into another.
    let switchLength: Int

    /// Starts with only this sound.
    init(_ type: NoiseType, sampleRate: Double) {
        switchLength = max(1, Int(BinauralGenerator.noiseSwitchDuration * sampleRate))
        let share = Share(length: switchLength)
        white = share
        pink = share
        brown = share
        oceanSwells = share
        oceanSurf = share
        jump(to: type)
    }

    mutating func jump(to type: NoiseType) {
        white.jump(isChosen: type == .white)
        pink.jump(isChosen: type == .pink)
        brown.jump(isChosen: type == .brown)
        oceanSwells.jump(isChosen: type == .oceanSwells)
        oceanSurf.jump(isChosen: type == .oceanSurf)
    }

    /// Moves one sample closer to having only this sound.
    mutating func move(toward type: NoiseType) {
        white.move(isChosen: type == .white)
        pink.move(isChosen: type == .pink)
        brown.move(isChosen: type == .brown)
        oceanSwells.move(isChosen: type == .oceanSwells)
        oceanSurf.move(isChosen: type == .oceanSurf)
    }

    /// One sound's part of the mix.
    struct Share {
        /// The weight, counted in samples so that it lands exactly on 0 and 1.
        private var position = 0
        private let length: Int
        /// What to multiply the sound by.
        ///
        /// A quarter of a sine wave instead of a straight line. Unrelated noises
        /// add up by power, which is height squared, so two at half height would
        /// sound quieter than one at full height. These two curves always have
        /// squares that add up to 1.
        private(set) var gain = 0.0

        fileprivate init(length: Int) {
            self.length = length
        }

        fileprivate mutating func jump(isChosen: Bool) {
            position = isChosen ? length : 0
            gain = isChosen ? 1 : 0
        }

        fileprivate mutating func move(isChosen: Bool) {
            let next = isChosen ? min(length, position + 1) : max(0, position - 1)
            guard next != position else { return }
            position = next
            gain = next == length ? 1 : sin(Double(next) / Double(length) * .pi / 2)
        }
    }
}
