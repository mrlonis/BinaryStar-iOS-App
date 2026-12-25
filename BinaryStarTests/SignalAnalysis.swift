//
//  SignalAnalysis.swift
//  BinaryStarTests
//

import Foundation
@testable import BinaryStar

/// Renders a generator into arrays, in uneven block sizes like real hardware.
struct Recorder {
    let sampleRate: Double
    private(set) var left: [Float] = []
    private(set) var right: [Float] = []
    var generator: BinauralGenerator
    private var blockIndex = 0

    init(sampleRate: Double, waveSeed: UInt64 = 1) {
        self.sampleRate = sampleRate
        generator = BinauralGenerator(sampleRate: sampleRate, waveSeed: waveSeed)
    }

    mutating func record(_ targets: ToneTargets, seconds: Double) {
        let blockSizes = [512, 471, 1024, 64, 4096]
        var remaining = Int((seconds * sampleRate).rounded())
        var leftBlock = [Float](repeating: .nan, count: 4096)
        var rightBlock = leftBlock
        while remaining > 0 {
            let count = min(remaining, blockSizes[blockIndex % blockSizes.count])
            generator.render(targets, left: &leftBlock, right: &rightBlock, frameCount: count)
            left.append(contentsOf: leftBlock[..<count])
            right.append(contentsOf: rightBlock[..<count])
            remaining -= count
            blockIndex += 1
        }
    }

    /// Forgets what was recorded but keeps the generator running.
    mutating func discard() {
        left.removeAll(keepingCapacity: true)
        right.removeAll(keepingCapacity: true)
    }
}

/// Frequency from the average spacing of upward zero crossings.
func measuredFrequency(of signal: [Float], sampleRate: Double) -> Double {
    var first: Double?
    var last = 0.0
    var cycles = -1
    for index in 1..<signal.count where signal[index - 1] < 0 && signal[index] >= 0 {
        let before = Double(signal[index - 1])
        let after = Double(signal[index])
        last = Double(index - 1) + before / (before - after)
        first = first ?? last
        cycles += 1
    }
    guard let first, cycles > 0 else { return 0 }
    return Double(cycles) * sampleRate / (last - first)
}

/// Level of one exact frequency. The signal must last a whole number of
/// seconds and the frequency must be a whole number of Hz.
func amplitude(of frequency: Double, in signal: [Float], sampleRate: Double) -> Double {
    var sine = 0.0
    var cosine = 0.0
    for (index, sample) in signal.enumerated() {
        let angle = 2 * Double.pi * frequency * Double(index) / sampleRate
        sine += Double(sample) * sin(angle)
        cosine += Double(sample) * cos(angle)
    }
    return 2 * hypot(sine, cosine) / Double(signal.count)
}

/// The largest sample left after removing one frequency. Near zero means the
/// signal is that pure tone and nothing else.
func largestResidual(afterRemoving frequency: Double, from signal: [Float], sampleRate: Double) -> Double {
    var sine = 0.0
    var cosine = 0.0
    for (index, sample) in signal.enumerated() {
        let angle = 2 * Double.pi * frequency * Double(index) / sampleRate
        sine += Double(sample) * sin(angle)
        cosine += Double(sample) * cos(angle)
    }
    sine *= 2 / Double(signal.count)
    cosine *= 2 / Double(signal.count)
    var largest = 0.0
    for (index, sample) in signal.enumerated() {
        let angle = 2 * Double.pi * frequency * Double(index) / sampleRate
        largest = max(largest, abs(Double(sample) - sine * sin(angle) - cosine * cos(angle)))
    }
    return largest
}

func peak(_ signal: some Sequence<Float>) -> Double {
    signal.reduce(0) { max($0, Double(abs($1))) }
}

func rms(_ signal: [Float]) -> Double {
    sqrt(signal.reduce(0) { $0 + Double($1) * Double($1) } / Double(signal.count))
}

/// Levels over time: the loudest sample in each block of this many seconds.
func levels(_ signal: [Float], every seconds: Double, sampleRate: Double) -> [Double] {
    let length = Int(seconds * sampleRate)
    return stride(from: 0, to: signal.count - length + 1, by: length).map { peak(signal[$0..<($0 + length)]) }
}

/// The biggest step between neighboring samples. A click shows up here.
func largestStep(_ signal: [Float]) -> Double {
    zip(signal, signal.dropFirst()).reduce(0) { max($0, Double(abs($1.1 - $1.0))) }
}

/// The biggest change in slope. This catches smaller clicks than
/// `largestStep`, because a smooth wave changes slope very slowly.
func largestBend(_ signal: [Float]) -> Double {
    var largest = 0.0
    for index in 2..<signal.count {
        let bend = Double(signal[index]) - 2 * Double(signal[index - 1]) + Double(signal[index - 2])
        largest = max(largest, abs(bend))
    }
    return largest
}

/// Two identical generators, one of them without noise, so that subtracting one
/// from the other leaves only the noise.
struct NoiseRecorder {
    private(set) var mixed: Recorder
    private var toneOnly: Recorder

    init(sampleRate: Double, waveSeed: UInt64 = 1) {
        mixed = Recorder(sampleRate: sampleRate, waveSeed: waveSeed)
        toneOnly = Recorder(sampleRate: sampleRate, waveSeed: waveSeed)
    }

    var timeRemaining: Double {
        get { mixed.generator.timeRemaining }
        set {
            mixed.generator.timeRemaining = newValue
            toneOnly.generator.timeRemaining = newValue
        }
    }

    /// Renders and returns this much noise, forgetting what came before.
    mutating func record(_ targets: ToneTargets, seconds: Double) -> (left: [Float], right: [Float]) {
        mixed.discard()
        toneOnly.discard()
        mixed.record(targets, seconds: seconds)
        var quiet = targets
        quiet.noiseLevel = 0
        toneOnly.record(quiet, seconds: seconds)
        return (difference(mixed.left, toneOnly.left), difference(mixed.right, toneOnly.right))
    }
}

func difference(_ signal: [Float], _ other: [Float]) -> [Float] {
    var result = signal
    for index in result.indices { result[index] -= other[index] }
    return result
}

/// How closely two signals are related, from 0 for not at all to 1 for the same.
func correlation(_ signal: [Float], _ other: [Float]) -> Double {
    var overlap = 0.0
    for index in signal.indices { overlap += Double(signal[index]) * Double(other[index]) }
    return abs(overlap / Double(signal.count)) / (rms(signal) * rms(other))
}
