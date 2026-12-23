//
//  BinauralGenerator.swift
//  BinaryStar
//

import Darwin

/// What the generator should be producing. Changes are always smoothed.
nonisolated struct ToneTargets: Equatable, Sendable {
    var leftFrequency = 200.0
    var rightFrequency = 206.0
    /// 0 to 1.
    var noiseLevel = 0.2
    var isPlaying = false
}

/// Fills plain buffers with one tone per ear plus pink noise.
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

    private var left: Ear
    private var right: Ear
    private var noiseLevel: LinearRamp
    /// Position in the play/stop fade: 0 is silent, 1 is full level.
    private var fade = 0.0
    private let fadeInStep: Double
    private let fadeOutStep: Double

    /// True once a fade-out has finished and nothing is audible.
    var isSilent: Bool { fade == 0 }

    init(sampleRate: Double) {
        let targets = ToneTargets()
        left = Ear(frequency: targets.leftFrequency, sampleRate: sampleRate, noiseSeed: 0x9E37_79B9_7F4A_7C15)
        right = Ear(frequency: targets.rightFrequency, sampleRate: sampleRate, noiseSeed: 0xD1B5_4A32_D192_ED03)
        noiseLevel = LinearRamp(targets.noiseLevel, duration: Self.smoothingDuration, sampleRate: sampleRate)
        fadeInStep = 1 / (Self.fadeInDuration * sampleRate)
        fadeOutStep = 1 / (Self.fadeOutDuration * sampleRate)
    }

    mutating func render(
        _ targets: ToneTargets,
        left leftOutput: UnsafeMutablePointer<Float>,
        right rightOutput: UnsafeMutablePointer<Float>,
        frameCount: Int
    ) {
        if isSilent {
            guard targets.isPlaying else {
                leftOutput.update(repeating: 0, count: frameCount)
                rightOutput.update(repeating: 0, count: frameCount)
                return
            }
            // Nothing is audible yet, so begin at the requested settings
            // instead of gliding in from the previous ones.
            left.frequency.jump(to: targets.leftFrequency)
            right.frequency.jump(to: targets.rightFrequency)
            noiseLevel.jump(to: targets.noiseLevel)
        } else {
            left.frequency.glide(to: targets.leftFrequency)
            right.frequency.glide(to: targets.rightFrequency)
            noiseLevel.glide(to: targets.noiseLevel)
        }

        var frame = 0
        while frame < frameCount {
            fade = targets.isPlaying ? min(1, fade + fadeInStep) : max(0, fade - fadeOutStep)
            // An S-curve, so fades start and finish gently.
            let gain = fade * fade * (3 - 2 * fade)
            let noise = noiseLevel.next() * Self.noiseLevel
            leftOutput[frame] = Float(gain * left.next(noiseLevel: noise))
            rightOutput[frame] = Float(gain * right.next(noiseLevel: noise))
            frame += 1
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
    var frequency: LinearRamp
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
        noise = PinkNoise(seed: noiseSeed)
        sampleDuration = 1 / sampleRate
    }

    mutating func next(noiseLevel: Double) -> Double {
        let tone = sin(2 * .pi * phase) * BinauralGenerator.toneLevel
        phase += frequency.next() * sampleDuration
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
