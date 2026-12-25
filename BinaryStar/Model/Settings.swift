//
//  Settings.swift
//  BinaryStar
//

import Foundation

/// Everything the app remembers between launches. Values are always in range.
nonisolated struct Settings: Equatable, Sendable {
    var leftFrequency = 200.0 {
        didSet { leftFrequency = Frequency.allowed(leftFrequency) }
    }
    var rightFrequency = 206.0 {
        didSet { rightFrequency = Frequency.allowed(rightFrequency) }
    }
    /// 0 to 1.
    var noiseLevel = 0.2 {
        didSet { noiseLevel = min(max(noiseLevel, 0), 1) }
    }
    var noiseType = NoiseType.pink
    /// 0 when the timer is off.
    var timerMinutes = 0 {
        didSet { if !Self.timerOptions.contains(timerMinutes) { timerMinutes = 0 } }
    }
    var ending = SessionEnding.sleep

    static let timerOptions = [0, 10, 20, 30, 45, 60]

    init() {}

    var tones: TonePair {
        TonePair(left: leftFrequency, right: rightFrequency)
    }

    /// How long a session lasts, in seconds. Endless when the timer is off.
    var sessionLength: Double {
        timerMinutes == 0 ? .infinity : Double(timerMinutes) * 60
    }
}

nonisolated extension Settings {
    private enum Key {
        static let leftFrequency = "leftFrequency"
        static let rightFrequency = "rightFrequency"
        static let noiseLevel = "noiseLevel"
        static let noiseType = "noiseType"
        static let timerMinutes = "timerMinutes"
        static let ending = "timerEnding"
    }

    init(from defaults: UserDefaults) {
        self.init()
        func update(_ value: inout Double, from key: String) {
            if defaults.object(forKey: key) != nil { value = defaults.double(forKey: key) }
        }
        update(&leftFrequency, from: Key.leftFrequency)
        update(&rightFrequency, from: Key.rightFrequency)
        update(&noiseLevel, from: Key.noiseLevel)
        noiseType = NoiseType(rawValue: UInt8(clamping: defaults.integer(forKey: Key.noiseType))) ?? .pink
        timerMinutes = defaults.integer(forKey: Key.timerMinutes)
        ending = SessionEnding(rawValue: UInt8(clamping: defaults.integer(forKey: Key.ending))) ?? .sleep
    }

    func save(to defaults: UserDefaults) {
        defaults.set(leftFrequency, forKey: Key.leftFrequency)
        defaults.set(rightFrequency, forKey: Key.rightFrequency)
        defaults.set(noiseLevel, forKey: Key.noiseLevel)
        defaults.set(Int(noiseType.rawValue), forKey: Key.noiseType)
        defaults.set(timerMinutes, forKey: Key.timerMinutes)
        defaults.set(Int(ending.rawValue), forKey: Key.ending)
    }
}
