//
//  BinauralGenerator.swift
//  BinaryStar
//

import Darwin

/// What the generator should be producing. Changes are always smoothed.
nonisolated struct ToneTargets: Equatable, Sendable {
    var tones = TonePair(left: 200, right: 206)
    // Separate properties, because an array could allocate on the audio thread.
    /// Nil while the pair is off.
    var secondPair: TonePair?
    var thirdPair: TonePair?
    /// 0.1 to 1. The same for every tone in both ears.
    var toneVolume = 1.0
    /// 0 to 1.
    var noiseLevel = 0.2
    var noiseType = NoiseType.pink
    /// Only matters while the generator has a time limit.
    var ending = SessionEnding.sleep
    /// Whether to begin at 12 Hz. Also needs a time limit.
    var easesIn = false
    /// The bells need a time limit too. All three are only read when a bell is struck.
    var startsWithBell = false
    var endsWithBell = false
    var bellSound = BellSound.singingBowl
    var isPlaying = false
}

/// Fills plain buffers with up to three tones per ear plus noise, runs the session
/// timer by counting the samples it plays, and rings a bell at its start and end.
///
/// Knows nothing about `AVAudioEngine`, so tests can render from it directly.
/// `render` runs on the real-time audio thread: it must not lock, allocate, log,
/// or call into Objective-C.
nonisolated struct BinauralGenerator {
    // Computed rather than stored, because Swift can initialize stored statics
    // lazily behind a lock, and the first use would be on the audio thread.

    /// Peak level of an ear's tones together at full volume, where 1.0 is the
    /// loudest possible sample. One tone gets all of it, and more share it.
    static var toneLevel: Double { 0.25 }
    /// Average (RMS) level of pink noise at 100%. `NoiseType` has the other
    /// sounds' levels. Peaks reach `noiseCap` about once in several minutes, so
    /// the cap is a safety net and not part of the sound.
    static var noiseLevel: Double { 0.125 }
    /// Tones and noise together can't exceed 0.25 + 0.7 = 0.95.
    static var noiseCap: Double { 0.7 }
    static var fadeInDuration: Double { 1.5 }
    static var fadeOutDuration: Double { 0.5 }
    static var smoothingDuration: Double { 0.05 }
    /// How long the second or third pair takes to fade in or out.
    static var pairFadeDuration: Double { 1.5 }
    /// How long the tone volume would take to go from 0 to 1. A small move of the
    /// slider is over at once, but a favorite can't make the volume jump.
    static var toneVolumeDuration: Double { 1 }
    /// How long one kind of noise takes to fade into another. If the level
    /// changes at the same time, it takes this long too.
    static var noiseSwitchDuration: Double { 1 }
    /// The least time that the ending's volume, or the beat in an ending or an
    /// ease-in, may take to cross its whole range. They're normally far slower than
    /// this. It matters when the timer or the ease-in switch changes partway
    /// through one, which would otherwise be a sudden jump.
    static var sessionGlideDuration: Double { 1.5 }
    /// How long the start bell rings alone, and how long everything else then takes
    /// to rise.
    static var startBellSoloDuration: Double { 2 }
    static var startBellRiseDuration: Double { 6 }
    /// A session that has played for less than this still gets its start bell.
    /// Connecting headphones can make the app rebuild its engine right after play,
    /// and the bell would otherwise be lost.
    static var startBellDeadline: Double { 1 }
    /// Each ear's starting point for its random numbers. Changing these would
    /// change how pink noise sounds in favorites that are already saved.
    static var noiseSeeds: (left: UInt64, right: UInt64) { (0x9E37_79B9_7F4A_7C15, 0xD1B5_4A32_D192_ED03) }

    /// Seconds of playing left. Infinite when there's no timer.
    var timeRemaining = Double.infinity
    /// Seconds of playing in the whole session. Infinite when there's no timer.
    var sessionLength = Double.infinity
    /// How far the tones have moved toward the Wake beat, from 0 to 1.
    var wakeAmount: Double { wakeGlide.value }
    /// How far the tones are from the settings toward 12 Hz, from 1 to 0.
    var easeInAmount: Double { easeInGlide.value }

    private var left: Ear
    private var right: Ear
    private var pairMix: PairMix
    private var toneVolume: RateLimited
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
    private var easeInGlide: RateLimited
    private var bell: Bell
    /// Whether the end bell has been struck in this countdown.
    private var hasStruckEndBell = false
    /// How far the tones and noise have risen after a start bell, from 0 to 1. They
    /// wait by this and not by `fade`, because a `fade` of 0 would end the session.
    private var rise = 1.0
    private let riseStep: Double
    /// Samples until the rise begins.
    private var riseDelay = 0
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
        pairMix = PairMix(sampleRate: sampleRate)
        toneVolume = RateLimited(targets.toneVolume, fullRangeDuration: Self.toneVolumeDuration, sampleRate: sampleRate)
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
        easeInGlide = wakeGlide
        bell = Bell(sampleRate: sampleRate)
        riseStep = 1 / (Self.startBellRiseDuration * sampleRate)
        sampleDuration = 1 / sampleRate
    }

    mutating func render(
        _ targets: ToneTargets,
        left leftOutput: UnsafeMutablePointer<Float>,
        right rightOutput: UnsafeMutablePointer<Float>,
        frameCount: Int
    ) {
        let isSecondOn = targets.secondPair != nil
        let isThirdOn = targets.thirdPair != nil
        if isSilent {
            guard targets.isPlaying, timeRemaining > 0 else {
                leftOutput.update(repeating: 0, count: frameCount)
                rightOutput.update(repeating: 0, count: frameCount)
                return
            }
            // Nothing is audible yet, so begin at the requested settings
            // instead of gliding in from the previous ones.
            Self.tune(&left.first, &right.first, to: targets.tones, isAudible: false)
            Self.tune(&left.second, &right.second, to: targets.secondPair, isAudible: false)
            Self.tune(&left.third, &right.third, to: targets.thirdPair, isAudible: false)
            pairMix.jump(second: isSecondOn, third: isThirdOn)
            toneVolume.jump(to: targets.toneVolume)
            noiseLevel.jump(to: targets.noiseLevel)
            noiseMix.jump(to: targets.noiseType)
            // An ocean that was playing before begins again with a new wave.
            swellsClock.stop()
            surfClock.stop()
            sessionGain.jump(to: targets.ending.gain(remaining: timeRemaining))
            wakeGlide.jump(to: targets.ending.wakeAmount(remaining: timeRemaining))
            easeInGlide.jump(to: easeInTarget(targets))
            // The rest of a bell that a pause cut off doesn't come back.
            bell.stop()
            hasStruckEndBell = false
            rise = 1
            riseDelay = 0
            // Without a time limit, this is infinity minus infinity, which isn't
            // less than anything.
            if targets.startsWithBell, sessionLength - timeRemaining < Self.startBellDeadline {
                bell.strike(targets.bellSound)
                fade = 1
                rise = 0
                riseDelay = Int((Self.startBellSoloDuration / sampleDuration).rounded())
            }
        } else {
            Self.tune(&left.first, &right.first, to: targets.tones, isAudible: true)
            Self.tune(&left.second, &right.second, to: targets.secondPair, isAudible: pairMix.second.weight > 0)
            Self.tune(&left.third, &right.third, to: targets.thirdPair, isAudible: pairMix.third.weight > 0)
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
        if hasStruckEndBell, timeRemaining > 0 {
            // The timer has restarted, so the sound comes back. With all of the bell
            // as well, it could be too loud and distort.
            bell.release()
            hasStruckEndBell = false
        }

        var frame = 0
        while frame < frameCount {
            fade = targets.isPlaying ? min(1, fade + fadeInStep) : max(0, fade - fadeOutStep)
            if targets.isPlaying { timeRemaining = max(0, timeRemaining - sampleDuration) }
            sessionGain.move(toward: targets.ending.gain(remaining: timeRemaining))
            wakeGlide.move(toward: targets.ending.wakeAmount(remaining: timeRemaining))
            easeInGlide.move(toward: easeInTarget(targets))

            pairMix.move(second: isSecondOn, third: isThirdOn)
            let tones = pairMix.levels
            toneVolume.move(toward: targets.toneVolume)
            let volume = toneVolume.value

            if riseDelay > 0 { riseDelay -= 1 } else if rise < 1 { rise = min(1, rise + riseStep) }

            let fadeGain = sCurve(fade)
            // A finished rise is exactly 1, which changes nothing at all.
            let gain = fadeGain * sessionGain.value * sCurve(rise)
            let level = noiseLevel.next()
            if level > 0 { noiseMix.move(toward: targets.noiseType) }
            Self.run(&swellsClock, &left.noise.oceanSwells, &right.noise.oceanSwells,
                     isAudible: level > 0 && noiseMix.oceanSwells.gain > 0)
            Self.run(&surfClock, &left.noise.oceanSurf, &right.noise.oceanSurf,
                     isAudible: level > 0 && noiseMix.oceanSurf.gain > 0)
            let shift = BeatShift(wakeAmount: wakeGlide.value, easeInAmount: easeInGlide.value)
            // As loud as the louder of the two, so that it never startles anyone who
            // has turned them down. The timer's fade doesn't apply to it.
            let ring = bell.isRinging ? fadeGain * max(volume, level) * bell.next() : 0
            leftOutput[frame] = Float(gain * left.next(tones, volume: volume, noiseLevel: level, noiseMix, shift) + ring)
            rightOutput[frame] = Float(gain * right.next(tones, volume: volume, noiseLevel: level, noiseMix, shift) + ring)
            frame += 1
        }

        // The timer ran out and its fade has finished. The end bell is all that's
        // left, and the session goes on until it has died away.
        if timeRemaining == 0, sessionGain.value == 0, !bell.isRinging {
            if targets.isPlaying, targets.endsWithBell, !hasStruckEndBell {
                bell.strike(targets.bellSound)
                hasStruckEndBell = true
                // Playing again just before the end could leave a fade-in unfinished,
                // which would blur the strike. Nothing can be heard at this moment.
                fade = 1
            } else {
                fade = 0
            }
        }
    }

    /// Where the ease-in should be now. Pausing needs no extra work, because the
    /// time remaining stands still.
    private func easeInTarget(_ targets: ToneTargets) -> Double {
        targets.easesIn ? EaseIn.amount(sessionLength: sessionLength, remaining: timeRemaining) : 0
    }

    /// Sends both ears' tones of one pair to new frequencies: gliding if the pair
    /// can be heard, and at once if it can't. A pair that's switched off keeps
    /// the ones it had while it fades out.
    private static func tune(_ left: inout Tone, _ right: inout Tone, to pair: TonePair?, isAudible: Bool) {
        guard let pair else { return }
        let wakePair = pair.atWake
        let easeInPair = pair.atEaseIn
        if isAudible {
            left.glide(to: pair.left, wakeFrequency: wakePair.left, easeInFrequency: easeInPair.left)
            right.glide(to: pair.right, wakeFrequency: wakePair.right, easeInFrequency: easeInPair.right)
        } else {
            left.jump(to: pair.left, wakeFrequency: wakePair.left, easeInFrequency: easeInPair.left)
            right.jump(to: pair.right, wakeFrequency: wakePair.right, easeInFrequency: easeInPair.right)
        }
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

/// How far every tone has moved away from its setting. Each amount is from 0 to 1.
///
/// Both can be above 0 for a moment, if the timer restarts during a Wake ramp.
/// They then move at the same speed in opposite directions, so together they
/// never pass 1, and no tone can leave the allowed range.
private nonisolated struct BeatShift {
    let wakeAmount: Double
    let easeInAmount: Double
}

/// One ear's tones and noise. The ears share only control values here, so their
/// tones never mix. The bell, added later, is the one signal that both of them get.
private nonisolated struct Ear {
    /// The tone from the pair on the main screen.
    var first: Tone
    // Separate properties, because an array could allocate on the audio thread.
    var second: Tone
    var third: Tone
    var noise: NoiseSources

    init(frequency: Double, sampleRate: Double, noiseSeed: UInt64) {
        first = Tone(frequency: frequency, sampleRate: sampleRate)
        // Each gets its own frequency before it's first heard.
        second = first
        third = first
        noise = NoiseSources(seed: noiseSeed, sampleRate: sampleRate)
    }

    /// Tones from pairs that are off aren't generated. The volume is only for the tones.
    mutating func next(
        _ levels: PairMix.Levels, volume: Double, noiseLevel: Double, _ mix: NoiseMix, _ shift: BeatShift
    ) -> Double {
        var tones = first.next(shift) * levels.first
        if levels.second > 0 { tones += second.next(shift) * levels.second }
        if levels.third > 0 { tones += third.next(shift) * levels.third }
        // A volume of 1 changes nothing at all.
        tones *= volume

        guard noiseLevel > 0 else { return tones }
        let cap = BinauralGenerator.noiseCap
        return tones + max(-cap, min(cap, noise.next(mix) * noiseLevel))
    }
}

/// One steady tone in one ear.
private nonisolated struct Tone {
    private var frequency: LinearRamp
    /// Where the Wake ending takes this tone.
    private var wakeFrequency: LinearRamp
    /// Where an ease-in starts this tone.
    private var easeInFrequency: LinearRamp
    /// Position within the current cycle, from 0 to 1. Advancing it a little per
    /// sample keeps the wave unbroken when the frequency changes. Working it out
    /// from elapsed time instead would jump to a different point in the wave.
    private var phase = 0.0
    private let sampleDuration: Double

    init(frequency: Double, sampleRate: Double) {
        self.frequency = LinearRamp(
            frequency,
            duration: BinauralGenerator.smoothingDuration,
            sampleRate: sampleRate
        )
        wakeFrequency = self.frequency
        easeInFrequency = self.frequency
        sampleDuration = 1 / sampleRate
    }

    mutating func jump(
        to newFrequency: Double, wakeFrequency newWakeFrequency: Double, easeInFrequency newEaseInFrequency: Double
    ) {
        frequency.jump(to: newFrequency)
        wakeFrequency.jump(to: newWakeFrequency)
        easeInFrequency.jump(to: newEaseInFrequency)
    }

    mutating func glide(
        to newFrequency: Double, wakeFrequency newWakeFrequency: Double, easeInFrequency newEaseInFrequency: Double
    ) {
        frequency.glide(to: newFrequency)
        wakeFrequency.glide(to: newWakeFrequency)
        easeInFrequency.glide(to: newEaseInFrequency)
    }

    /// From -1 to 1.
    mutating func next(_ shift: BeatShift) -> Double {
        let height = sin(2 * .pi * phase)
        let chosen = frequency.next()
        // An amount of 0 adds exactly 0.
        let current = chosen + (wakeFrequency.next() - chosen) * shift.wakeAmount
            + (easeInFrequency.next() - chosen) * shift.easeInAmount
        phase += current * sampleDuration
        if phase >= 1 { phase -= 1 }
        return height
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
