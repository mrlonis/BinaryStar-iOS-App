//
//  OceanNoise.swift
//  BinaryStar
//

import Darwin

/// What makes one ocean sound different from another.
nonisolated struct OceanShape: Sendable {
    /// Seconds that a wave takes to build.
    let rise: ClosedRange<Double>
    /// Seconds that it takes to die away.
    let fall: ClosedRange<Double>
    /// Seconds from the start of one wave to the start of the next.
    let gap: ClosedRange<Double>
    /// The smallest wave, where the largest is 1.
    let smallestWave: Double
    /// The level of the steady wash between waves.
    let bed: Double
    /// The level of the fizz as a wave breaks.
    let foam: Double
    /// The low-pass frequency with no wave, in Hz.
    let darkest: Double
    /// The low-pass frequency at the peak of a large wave, in Hz.
    let brightest: Double

    // Computed rather than stored, for the reason given in BinauralGenerator.

    /// Slow and distant.
    static var swells: OceanShape {
        OceanShape(
            rise: 3.6...5.2, fall: 6...8.5, gap: 9...14, smallestWave: 0.6,
            bed: 0.26, foam: 0.12, darkest: 240, brightest: 1_900
        )
    }

    /// Closer, and fizzing as each wave breaks.
    static var surf: OceanShape {
        OceanShape(
            rise: 2.6...4.2, fall: 5...7.5, gap: 7...12, smallestWave: 0.55,
            bed: 0.2, foam: 0.42, darkest: 260, brightest: 4_200
        )
    }
}

/// Decides when waves come and how large they are.
///
/// Both ears read the same clock, so a wave reaches them together, or up to half
/// a second apart. It only gives them levels to follow. They share no sound.
nonisolated struct WaveClock {
    /// How many samples pass between readings. The ears fill in the rest with
    /// straight lines, which saves working out these curves for every sample.
    static var stepLength: Int { 64 }

    struct Wave {
        /// Seconds since it began.
        var time = 0.0
        let rise: Double
        let fall: Double
        let size: Double
        /// Seconds from the left ear hearing it to the right ear hearing it.
        /// Negative if the right ear is first.
        let lag: Double
    }

    /// The levels for one ear.
    struct Reading {
        /// The water itself, which also sets how bright it sounds.
        var body = 0.0
        /// The fizz.
        var foam = 0.0
    }

    // Two waves take turns, so that they can overlap.
    private(set) var first: Wave?
    private(set) var second: Wave?
    private(set) var isRunning = false
    private var isSecondNext = false
    private var secondsToNextWave = 0.0
    private var frame = 0
    private var random: WhiteNoise
    private let shape: OceanShape
    private let stepDuration: Double

    init(_ shape: OceanShape, seed: UInt64, sampleRate: Double) {
        self.shape = shape
        random = WhiteNoise(seed: seed)
        stepDuration = Double(Self.stepLength) / sampleRate
    }

    /// Forgets the old waves and begins a new one, already 45% of the way up so
    /// that something is heard right away.
    mutating func start() {
        first = nil
        second = nil
        isSecondNext = false
        beginWave()
        if let rise = first?.rise { first?.time = rise * 0.45 }
        frame = 0
        isRunning = true
    }

    mutating func stop() {
        isRunning = false
    }

    /// Call once per sample. True when there are new readings to follow.
    mutating func tick() -> Bool {
        let isNewStep = frame == 0
        if isNewStep { advance() }
        frame += 1
        if frame == Self.stepLength { frame = 0 }
        return isNewStep
    }

    /// Moves on by one step of `stepLength` samples.
    mutating func advance() {
        first?.time += stepDuration
        second?.time += stepDuration
        secondsToNextWave -= stepDuration
        if secondsToNextWave <= 0 { beginWave() }
    }

    private mutating func beginWave() {
        let wave = Wave(
            rise: random.next(in: shape.rise),
            fall: random.next(in: shape.fall),
            size: random.next(in: shape.smallestWave...1),
            lag: random.next(in: -0.5...0.5)
        )
        if isSecondNext { second = wave } else { first = wave }
        isSecondNext.toggle()
        secondsToNextWave = random.next(in: shape.gap)
    }

    /// The levels that one ear should reach by the end of this step.
    func read(isRight: Bool) -> Reading {
        let one = first?.reading(isRight: isRight) ?? Reading()
        let other = second?.reading(isRight: isRight) ?? Reading()
        return Reading(body: min(one.body + other.body, 1.15), foam: min(one.foam + other.foam, 1.15))
    }
}

nonisolated extension WaveClock.Wave {
    /// This wave's part of the levels. Both are zero once it has finished.
    func reading(isRight: Bool) -> WaveClock.Reading {
        let time = time - max(0, isRight ? lag : -lag)

        let risen = smooth(time / rise)
        let fallen = clamp((time - rise) / fall)

        // The foam comes in late in the rise and outlasts the wave a little.
        let foamed = smooth((time - rise * 0.6) / (rise * 0.5))
        let faded = clamp((time - rise * 0.85) / (fall * 1.15))

        return WaveClock.Reading(
            body: size * risen * risen * pow(1 - fallen, 2.2),
            foam: size * foamed * pow(1 - faded, 1.6)
        )
    }

    private func clamp(_ value: Double) -> Double {
        min(1, max(0, value))
    }

    /// An S-curve from 0 to 1.
    private func smooth(_ value: Double) -> Double {
        let value = clamp(value)
        return value * value * (3 - 2 * value)
    }
}

/// One ear's ocean, made from this ear's own noise.
nonisolated struct OceanNoise {
    private var wavePink: PinkNoise
    private var bedPink: PinkNoise
    private var foamWhite: WhiteNoise

    // Levels from the wave clock, and how much each changes per sample.
    private var level = WaveClock.Reading()
    private var levelStep = WaveClock.Reading()
    private var waveAmount = 0.0
    private var waveAmountStep = 0.0

    // Filter outputs. Most filters run twice, for a steeper slope.
    private var wave1 = 0.0
    private var wave2 = 0.0
    private var bed = 0.0
    private var rumble1 = 0.0
    private var rumble2 = 0.0
    private var hiss1 = 0.0
    private var hiss2 = 0.0

    private let shape: OceanShape
    private let sampleRate: Double
    private let bedAmount: Double
    private let rumbleAmount: Double
    private let hissAmount: Double

    init(_ shape: OceanShape, seeds: inout SeedSequence, sampleRate: Double) {
        wavePink = PinkNoise(seed: seeds.next())
        bedPink = PinkNoise(seed: seeds.next())
        foamWhite = WhiteNoise(seed: seeds.next())
        self.shape = shape
        self.sampleRate = sampleRate
        bedAmount = lowPassAmount(320, sampleRate: sampleRate)
        rumbleAmount = lowPassAmount(90, sampleRate: sampleRate)
        hissAmount = lowPassAmount(1_400, sampleRate: sampleRate)
    }

    /// Begins from silence at these levels.
    mutating func start(at reading: WaveClock.Reading) {
        level = reading
        waveAmount = brightness(at: reading.body)
        wave1 = 0
        wave2 = 0
        bed = 0
        rumble1 = 0
        rumble2 = 0
        hiss1 = 0
        hiss2 = 0
    }

    /// Heads for new levels in a straight line until the clock's next step.
    mutating func follow(_ reading: WaveClock.Reading) {
        let length = Double(WaveClock.stepLength)
        levelStep.body = (reading.body - level.body) / length
        levelStep.foam = (reading.foam - level.foam) / length
        waveAmountStep = (brightness(at: reading.body) - waveAmount) / length
    }

    /// The low-pass amount for the wave, which gets brighter as it grows.
    private func brightness(at body: Double) -> Double {
        let frequency = shape.darkest + (shape.brightest - shape.darkest) * pow(min(1, body), 1.6)
        return lowPassAmount(frequency, sampleRate: sampleRate)
    }

    mutating func next() -> Double {
        level.body += levelStep.body
        level.foam += levelStep.foam
        waveAmount += waveAmountStep

        wave1 += waveAmount * (wavePink.next() - wave1)
        wave2 += waveAmount * (wave1 - wave2)
        // A steady, dull wash that never stops.
        bed += bedAmount * (bedPink.next() - bed)

        // Takes out the deep rumble below about 90 Hz, which uses up headroom
        // and is barely heard.
        var water = wave2 * level.body * 1.25 + bed * shape.bed * 2
        rumble1 += rumbleAmount * (water - rumble1)
        water -= rumble1
        rumble2 += rumbleAmount * (water - rumble2)
        water -= rumble2

        // The foam is only the part of the noise above about 1,400 Hz.
        let white = foamWhite.next()
        hiss1 += hissAmount * (white - hiss1)
        let hiss = white - hiss1
        hiss2 += hissAmount * (hiss - hiss2)
        return water + (hiss - hiss2) * level.foam * shape.foam
    }
}
