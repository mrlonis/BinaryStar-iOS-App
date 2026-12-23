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
    /// Only matters while the generator has a time limit.
    var ending = SessionEnding.sleep
    var isPlaying = false
}

/// Fills plain buffers with one tone per ear plus pink noise, and runs the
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
    /// Average (RMS) noise level at 100%. Peaks reach `noiseCap` about once in
    /// several minutes, so the cap is a safety net and not part of the sound.
    static var noiseLevel: Double { 0.125 }
    /// Tone and noise together can't exceed 0.25 + 0.7 = 0.95.
    static var noiseCap: Double { 0.7 }
    static var fadeInDuration: Double { 1.5 }
    static var fadeOutDuration: Double { 0.5 }
    static var smoothingDuration: Double { 0.05 }
    /// The least time the ending's volume or beat may take to cross its whole
    /// range. Normal endings are far slower than this. It matters when the timer
    /// changes partway through one, which would otherwise be a sudden jump.
    static var sessionGlideDuration: Double { 1.5 }

    /// Seconds of playing left. Infinite when there's no timer.
    var timeRemaining = Double.infinity
    /// How far the tones have moved toward the Wake beat, from 0 to 1.
    var wakeAmount: Double { wakeGlide.value }

    private var left: Ear
    private var right: Ear
    private var noiseLevel: LinearRamp
    /// Position in the play/stop fade: 0 is silent, 1 is full level.
    private var fade = 0.0
    private let fadeInStep: Double
    private let fadeOutStep: Double
    private var sessionGain: RateLimited
    private var wakeGlide: RateLimited
    private let sampleDuration: Double

    /// True once a fade-out or a timed session has finished and nothing is audible.
    var isSilent: Bool { fade == 0 }

    init(sampleRate: Double) {
        let targets = ToneTargets()
        left = Ear(frequency: targets.tones.left, sampleRate: sampleRate, noiseSeed: 0x9E37_79B9_7F4A_7C15)
        right = Ear(frequency: targets.tones.right, sampleRate: sampleRate, noiseSeed: 0xD1B5_4A32_D192_ED03)
        noiseLevel = LinearRamp(targets.noiseLevel, duration: Self.smoothingDuration, sampleRate: sampleRate)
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
            sessionGain.jump(to: targets.ending.gain(remaining: timeRemaining))
            wakeGlide.jump(to: targets.ending.wakeAmount(remaining: timeRemaining))
        } else {
            left.glide(to: targets.tones.left, wakeFrequency: wakeTones.left)
            right.glide(to: targets.tones.right, wakeFrequency: wakeTones.right)
            noiseLevel.glide(to: targets.noiseLevel)
        }

        var frame = 0
        while frame < frameCount {
            fade = targets.isPlaying ? min(1, fade + fadeInStep) : max(0, fade - fadeOutStep)
            if targets.isPlaying { timeRemaining = max(0, timeRemaining - sampleDuration) }
            sessionGain.move(toward: targets.ending.gain(remaining: timeRemaining))
            wakeGlide.move(toward: targets.ending.wakeAmount(remaining: timeRemaining))

            // An S-curve, so fades start and finish gently.
            let gain = fade * fade * (3 - 2 * fade) * sessionGain.value
            let noise = noiseLevel.next() * Self.noiseLevel
            leftOutput[frame] = Float(gain * left.next(noiseLevel: noise, wakeAmount: wakeGlide.value))
            rightOutput[frame] = Float(gain * right.next(noiseLevel: noise, wakeAmount: wakeGlide.value))
            frame += 1
        }

        // The timer ran out and its fade has finished.
        if timeRemaining == 0, sessionGain.value == 0 { fade = 0 }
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
    private var noise: PinkNoise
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
        noise = PinkNoise(seed: noiseSeed)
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

    mutating func next(noiseLevel: Double, wakeAmount: Double) -> Double {
        let tone = sin(2 * .pi * phase) * BinauralGenerator.toneLevel
        let chosen = frequency.next()
        let current = chosen + (wakeFrequency.next() - chosen) * wakeAmount
        phase += current * sampleDuration
        if phase >= 1 { phase -= 1 }

        guard noiseLevel > 0 else { return tone }
        let cap = BinauralGenerator.noiseCap
        return tone + max(-cap, min(cap, noise.next() * noiseLevel))
    }
}

/// Moves a value to its target in a straight line over a fixed time, so that
/// changes don't click.
private nonisolated struct LinearRamp {
    private var value: Double
    private var target: Double
    private var step = 0.0
    private var remaining = 0
    private let length: Int

    init(_ value: Double, duration: Double, sampleRate: Double) {
        self.value = value
        target = value
        length = max(1, Int(duration * sampleRate))
    }

    mutating func jump(to newTarget: Double) {
        value = newTarget
        target = newTarget
        remaining = 0
    }

    mutating func glide(to newTarget: Double) {
        guard newTarget != target else { return }
        target = newTarget
        step = (target - value) / Double(length)
        remaining = length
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
