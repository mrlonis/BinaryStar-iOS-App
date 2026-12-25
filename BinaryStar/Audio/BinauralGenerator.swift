//
//  BinauralGenerator.swift
//  BinaryStar
//

import Darwin

/// What the generator should be producing. Changes are always smoothed.
nonisolated struct ToneTargets: Equatable, Sendable {
    var tones = TonePair(left: 200, right: 206)
    /// 0 to 1.
    var noiseLevel = 0.2
    var noiseType = NoiseType.pink
    /// Only matters while the generator has a time limit.
    var ending = SessionEnding.sleep
    var isPlaying = false
}

/// Fills plain buffers with one tone per ear plus noise, and runs the
/// session timer by counting the samples it plays.
///
/// Knows nothing about `AVAudioEngine`, so tests can render from it directly.
/// `render` runs on the real-time audio thread: it must not lock, allocate, log,
/// or call into Objective-C.
nonisolated struct BinauralGenerator {
    // Computed rather than stored, because Swift can initialize stored statics
    // lazily behind a lock, and the first use would be on the audio thread.

    /// Peak level of each tone, where 1.0 is the loudest possible sample.
    static var toneLevel: Double { 0.25 }
    /// Average (RMS) level of pink noise at 100%. `NoiseType` has the other
    /// sounds' levels. Peaks reach `noiseCap` about once in several minutes, so
    /// the cap is a safety net and not part of the sound.
    static var noiseLevel: Double { 0.125 }
    /// Tone and noise together can't exceed 0.25 + 0.7 = 0.95.
    static var noiseCap: Double { 0.7 }
    static var fadeInDuration: Double { 1.5 }
    static var fadeOutDuration: Double { 0.5 }
    static var smoothingDuration: Double { 0.05 }
    /// How long one kind of noise takes to fade into another. If the level
    /// changes at the same time, it takes this long too.
    static var noiseSwitchDuration: Double { 1 }
    /// The least time the ending's volume or beat may take to cross its whole
    /// range. Normal endings are far slower than this. It matters when the timer
    /// changes partway through one, which would otherwise be a sudden jump.
    static var sessionGlideDuration: Double { 1.5 }
    /// Each ear's starting point for its random numbers. Changing these would
    /// change how pink noise sounds in favorites that are already saved.
    static var noiseSeeds: (left: UInt64, right: UInt64) { (0x9E37_79B9_7F4A_7C15, 0xD1B5_4A32_D192_ED03) }

    /// Seconds of playing left. Infinite when there's no timer.
    var timeRemaining = Double.infinity
    /// How far the tones have moved toward the Wake beat, from 0 to 1.
    var wakeAmount: Double { wakeGlide.value }

    private var left: Ear
    private var right: Ear
    private var noiseLevel: LinearRamp
    private var noiseMix: NoiseMix
    /// The sound that was last asked for. The mix may still be on its way there.
    private var noiseType: NoiseType
    // Separate clocks, because both oceans are heard while one fades into the other.
    private var swellsClock: WaveClock
    private var surfClock: WaveClock
    /// Position in the play/stop fade: 0 is silent, 1 is full level.
    private var fade = 0.0
    private let fadeInStep: Double
    private let fadeOutStep: Double
    private var sessionGain: RateLimited
    private var wakeGlide: RateLimited
    private let sampleDuration: Double

    /// True once a fade-out or a timed session has finished and nothing is audible.
    var isSilent: Bool { fade == 0 }

    /// The wave seed decides when ocean waves come and how large they are. Real
    /// playback needs a random one, or every session would begin with the same waves.
    /// It mustn't be 0, which would give the clocks the same seeds as the left ear.
    init(sampleRate: Double, waveSeed: UInt64 = 1) {
        let targets = ToneTargets()
        left = Ear(frequency: targets.tones.left, sampleRate: sampleRate, noiseSeed: Self.noiseSeeds.left)
        right = Ear(frequency: targets.tones.right, sampleRate: sampleRate, noiseSeed: Self.noiseSeeds.right)
        noiseLevel = LinearRamp(targets.noiseLevel, duration: Self.smoothingDuration, sampleRate: sampleRate)
        noiseMix = NoiseMix(targets.noiseType, sampleRate: sampleRate)
        noiseType = targets.noiseType
        var waveSeeds = SeedSequence(waveSeed)
        swellsClock = WaveClock(.swells, seed: waveSeeds.next(), sampleRate: sampleRate)
        surfClock = WaveClock(.surf, seed: waveSeeds.next(), sampleRate: sampleRate)
        fadeInStep = 1 / (Self.fadeInDuration * sampleRate)
        fadeOutStep = 1 / (Self.fadeOutDuration * sampleRate)
        sessionGain = RateLimited(1, fullRangeDuration: Self.sessionGlideDuration, sampleRate: sampleRate)
        wakeGlide = RateLimited(0, fullRangeDuration: Self.sessionGlideDuration, sampleRate: sampleRate)
        sampleDuration = 1 / sampleRate
    }

    mutating func render(
        _ targets: ToneTargets,
        left leftOutput: UnsafeMutablePointer<Float>,
        right rightOutput: UnsafeMutablePointer<Float>,
        frameCount: Int
    ) {
        let wakeTones = targets.tones.atWake
        if isSilent {
            guard targets.isPlaying, timeRemaining > 0 else {
                leftOutput.update(repeating: 0, count: frameCount)
                rightOutput.update(repeating: 0, count: frameCount)
                return
            }
            // Nothing is audible yet, so begin at the requested settings
            // instead of gliding in from the previous ones.
            left.jump(to: targets.tones.left, wakeFrequency: wakeTones.left)
            right.jump(to: targets.tones.right, wakeFrequency: wakeTones.right)
            noiseLevel.jump(to: targets.noiseLevel)
            noiseMix.jump(to: targets.noiseType)
            // An ocean that was playing before begins again with a new wave.
            swellsClock.stop()
            surfClock.stop()
            sessionGain.jump(to: targets.ending.gain(remaining: timeRemaining))
            wakeGlide.jump(to: targets.ending.wakeAmount(remaining: timeRemaining))
        } else {
            left.glide(to: targets.tones.left, wakeFrequency: wakeTones.left)
            right.glide(to: targets.tones.right, wakeFrequency: wakeTones.right)
            if noiseLevel.value == 0 {
                // There's nothing to fade out, so the new sound starts by itself.
                noiseMix.jump(to: targets.noiseType)
                noiseLevel.glide(to: targets.noiseLevel)
            } else if targets.noiseType != noiseType {
                // A favorite can change the level too. At the usual speed, the old
                // sound would jump to the new one's level before fading out.
                noiseLevel.glide(to: targets.noiseLevel, length: noiseMix.switchLength)
            } else {
                noiseLevel.glide(to: targets.noiseLevel)
            }
        }
        noiseType = targets.noiseType

        var frame = 0
        while frame < frameCount {
            fade = targets.isPlaying ? min(1, fade + fadeInStep) : max(0, fade - fadeOutStep)
            if targets.isPlaying { timeRemaining = max(0, timeRemaining - sampleDuration) }
            sessionGain.move(toward: targets.ending.gain(remaining: timeRemaining))
            wakeGlide.move(toward: targets.ending.wakeAmount(remaining: timeRemaining))

            // An S-curve, so fades start and finish gently.
            let gain = fade * fade * (3 - 2 * fade) * sessionGain.value
            let level = noiseLevel.next()
            if level > 0 { noiseMix.move(toward: targets.noiseType) }
            Self.run(&swellsClock, &left.noise.oceanSwells, &right.noise.oceanSwells,
                     isAudible: level > 0 && noiseMix.oceanSwells.gain > 0)
            Self.run(&surfClock, &left.noise.oceanSurf, &right.noise.oceanSurf,
                     isAudible: level > 0 && noiseMix.oceanSurf.gain > 0)
            leftOutput[frame] = Float(gain * left.next(noiseLevel: level, noiseMix, wakeAmount: wakeGlide.value))
            rightOutput[frame] = Float(gain * right.next(noiseLevel: level, noiseMix, wakeAmount: wakeGlide.value))
            frame += 1
        }

        // The timer ran out and its fade has finished.
        if timeRemaining == 0, sessionGain.value == 0 { fade = 0 }
    }

    /// Moves one ocean's waves along by a sample. They stop while it can't be
    /// heard, and begin with a new wave when it can be again.
    private static func run(
        _ clock: inout WaveClock, _ left: inout OceanNoise, _ right: inout OceanNoise, isAudible: Bool
    ) {
        guard isAudible else {
            clock.stop()
            return
        }
        if !clock.isRunning {
            clock.start()
            left.start(at: clock.read(isRight: false))
            right.start(at: clock.read(isRight: true))
        }
        if clock.tick() {
            left.follow(clock.read(isRight: false))
            right.follow(clock.read(isRight: true))
        }
    }

    /// Makes the output silent at once, with no fade. This can click, so it's
    /// only for when headphones vanish and nothing may reach the speaker.
    mutating func cut() {
        fade = 0
    }
}

/// One ear's tone and noise. The ears share no signal, only control values.
private nonisolated struct Ear {
    private var frequency: LinearRamp
    /// Where the Wake ending takes this ear.
    private var wakeFrequency: LinearRamp
    var noise: NoiseSources
    /// Position within the current cycle, from 0 to 1. Advancing it a little per
    /// sample keeps the wave unbroken when the frequency changes. Working it out
    /// from elapsed time instead would jump to a different point in the wave.
    private var phase = 0.0
    private let sampleDuration: Double

    init(frequency: Double, sampleRate: Double, noiseSeed: UInt64) {
        self.frequency = LinearRamp(
            frequency,
            duration: BinauralGenerator.smoothingDuration,
            sampleRate: sampleRate
        )
        wakeFrequency = self.frequency
        noise = NoiseSources(seed: noiseSeed, sampleRate: sampleRate)
        sampleDuration = 1 / sampleRate
    }

    mutating func jump(to newFrequency: Double, wakeFrequency newWakeFrequency: Double) {
        frequency.jump(to: newFrequency)
        wakeFrequency.jump(to: newWakeFrequency)
    }

    mutating func glide(to newFrequency: Double, wakeFrequency newWakeFrequency: Double) {
        frequency.glide(to: newFrequency)
        wakeFrequency.glide(to: newWakeFrequency)
    }

    mutating func next(noiseLevel: Double, _ mix: NoiseMix, wakeAmount: Double) -> Double {
        let tone = sin(2 * .pi * phase) * BinauralGenerator.toneLevel
        let chosen = frequency.next()
        let current = chosen + (wakeFrequency.next() - chosen) * wakeAmount
        phase += current * sampleDuration
        if phase >= 1 { phase -= 1 }

        guard noiseLevel > 0 else { return tone }
        let cap = BinauralGenerator.noiseCap
        return tone + max(-cap, min(cap, noise.next(mix) * noiseLevel))
    }
}

/// One ear's own copy of every sound.
private nonisolated struct NoiseSources {
    private var white: WhiteNoise
    private var pink: PinkNoise
    private var brown: BrownNoise
    var oceanSwells: OceanNoise
    var oceanSurf: OceanNoise

    init(seed: UInt64, sampleRate: Double) {
        pink = PinkNoise(seed: seed)
        var seeds = SeedSequence(seed)
        white = WhiteNoise(seed: seeds.next())
        brown = BrownNoise(seed: seeds.next(), sampleRate: sampleRate)
        oceanSwells = OceanNoise(.swells, seeds: &seeds, sampleRate: sampleRate)
        oceanSurf = OceanNoise(.surf, seeds: &seeds, sampleRate: sampleRate)
    }

    /// The sounds in the mix at their 100% levels. The rest aren't generated.
    mutating func next(_ mix: NoiseMix) -> Double {
        var sum = 0.0
        if mix.white.gain > 0 { sum += white.next() * NoiseType.white.level * mix.white.gain }
        if mix.pink.gain > 0 { sum += pink.next() * NoiseType.pink.level * mix.pink.gain }
        if mix.brown.gain > 0 { sum += brown.next() * NoiseType.brown.level * mix.brown.gain }
        if mix.oceanSwells.gain > 0 { sum += oceanSwells.next() * NoiseType.oceanSwells.level * mix.oceanSwells.gain }
        if mix.oceanSurf.gain > 0 { sum += oceanSurf.next() * NoiseType.oceanSurf.level * mix.oceanSurf.gain }
        return sum
    }
}

/// Moves a value to its target in a straight line, so that changes don't click.
private nonisolated struct LinearRamp {
    private(set) var value: Double
    private var target: Double
    private var step = 0.0
    private var remaining = 0
    private let usualLength: Int

    init(_ value: Double, duration: Double, sampleRate: Double) {
        self.value = value
        target = value
        usualLength = max(1, Int(duration * sampleRate))
    }

    mutating func jump(to newTarget: Double) {
        value = newTarget
        target = newTarget
        remaining = 0
    }

    /// Takes the usual time unless given another length in samples. Asking for the
    /// same target again changes nothing, so a glide keeps the length it began with.
    mutating func glide(to newTarget: Double, length: Int? = nil) {
        guard newTarget != target else { return }
        target = newTarget
        remaining = length ?? usualLength
        step = (target - value) / Double(remaining)
    }

    mutating func next() -> Double {
        guard remaining > 0 else { return value }
        remaining -= 1
        // Land exactly on the target, so rounding errors can't build up.
        value = remaining == 0 ? target : value + step
        return value
    }
}

/// Follows a moving target exactly, unless that would be too sudden. Then it
/// catches up at a fixed rate.
private nonisolated struct RateLimited {
    private(set) var value: Double
    private let largestStep: Double

    init(_ value: Double, fullRangeDuration: Double, sampleRate: Double) {
        self.value = value
        largestStep = 1 / (fullRangeDuration * sampleRate)
    }

    mutating func jump(to target: Double) {
        value = target
    }

    mutating func move(toward target: Double) {
        value += max(-largestStep, min(largestStep, target - value))
        // Land exactly on the ends, so that silence is really silent.
        if abs(target - value) < 1e-12 { value = target }
    }
}
