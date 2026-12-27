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
    var secondPair = ExtraPair()
    var thirdPair = ExtraPair()
    /// How loud all the tones are together, from 0.1 to 1.
    var toneVolume = 1.0 {
        didSet { toneVolume = Self.allowedToneVolume(toneVolume) }
    }
    /// 0 to 1.
    var noiseLevel = 0.2 {
        didSet { noiseLevel = min(max(noiseLevel, 0), 1) }
    }
    var noiseType = NoiseType.pink
    /// 0 when the timer is off, and otherwise 5 to 480.
    var timerMinutes = 0 {
        didSet {
            if timerMinutes != 0, !Self.timerRange.contains(timerMinutes) { timerMinutes = 0 }
            if !Self.timerOptions.contains(timerMinutes) { customTimerMinutes = timerMinutes }
        }
    }
    /// The last length that wasn't one of the fixed choices, so that the Timer sheet can
    /// go on offering it. 0 until there is one.
    private(set) var customTimerMinutes = 0
    var ending = SessionEnding.sleep
    /// Whether timed sessions begin with an ease-in. Kept while the timer is off,
    /// when it does nothing.
    var easesIn = false
    /// Whether timed sessions begin and end with a bell, and which one. Kept while
    /// the timer is off, when they do nothing.
    var startsWithBell = false
    var endsWithBell = false
    var bellSound = BellSound.singingBowl
    /// Whether listening time is saved to Apple Health.
    var savesToHealth = false

    /// The top is the most there is, so the tones can't be turned up until they clip.
    static let toneVolumeRange = 0.1...1.0

    static func allowedToneVolume(_ value: Double) -> Double {
        min(max(value, toneVolumeRange.lowerBound), toneVolumeRange.upperBound)
    }

    /// The fixed choices.
    static let timerOptions = [0, 10, 20, 30, 45, 60]
    /// At 5 minutes, an ease-in is over 45 seconds before a Wake ending begins.
    static let timerRange = 5...480

    init() {}

    var tones: TonePair {
        TonePair(left: leftFrequency, right: rightFrequency)
    }

    /// The lengths in the Timer sheet, in order: the fixed ones, and the custom one if there is one.
    var timerChoices: [Int] {
        Set(Self.timerOptions + [customTimerMinutes]).sorted()
    }

    /// Reads a typed length. One outside the range becomes the nearest limit.
    static func parseTimerMinutes(_ text: String, locale: Locale = .current) -> Int? {
        guard let value = Double(typed: text, locale: locale) else { return nil }
        // Limited first, because a number can be too large for an `Int`.
        return Int(min(max(value, Double(timerRange.lowerBound)), Double(timerRange.upperBound)).rounded())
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
        static let toneVolume = "toneVolume"
        static let noiseLevel = "noiseLevel"
        static let noiseType = "noiseType"
        static let timerMinutes = "timerMinutes"
        static let customTimerMinutes = "customTimerMinutes"
        static let ending = "timerEnding"
        static let easesIn = "easesIn"
        static let startsWithBell = "startsWithBell"
        static let endsWithBell = "endsWithBell"
        static let bellSound = "bellSound"
        static let savesToHealth = "savesToHealth"
        static let secondPair = PairKeys(isOn: "secondPairIsOn", left: "secondPairLeft", right: "secondPairRight")
        static let thirdPair = PairKeys(isOn: "thirdPairIsOn", left: "thirdPairLeft", right: "thirdPairRight")
    }

    private struct PairKeys {
        let isOn: String
        let left: String
        let right: String
    }

    init(from defaults: UserDefaults) {
        self.init()
        load(from: defaults)
    }

    /// Not part of the initializer, because that doesn't run `didSet`, which is
    /// what corrects values that are out of range.
    private mutating func load(from defaults: UserDefaults) {
        func update(_ value: inout Double, from key: String) {
            if defaults.object(forKey: key) != nil { value = defaults.double(forKey: key) }
        }
        update(&leftFrequency, from: Key.leftFrequency)
        update(&rightFrequency, from: Key.rightFrequency)
        secondPair = Self.extraPair(Key.secondPair, in: defaults)
        thirdPair = Self.extraPair(Key.thirdPair, in: defaults)
        if let volume = Self.number(Key.toneVolume, in: defaults) { toneVolume = volume }
        update(&noiseLevel, from: Key.noiseLevel)
        noiseType = NoiseType(rawValue: UInt8(clamping: defaults.integer(forKey: Key.noiseType))) ?? .pink
        // Choosing the custom length first leaves it among the choices.
        timerMinutes = defaults.integer(forKey: Key.customTimerMinutes)
        timerMinutes = defaults.integer(forKey: Key.timerMinutes)
        ending = SessionEnding(rawValue: UInt8(clamping: defaults.integer(forKey: Key.ending))) ?? .sleep
        easesIn = defaults.bool(forKey: Key.easesIn)
        startsWithBell = defaults.bool(forKey: Key.startsWithBell)
        endsWithBell = defaults.bool(forKey: Key.endsWithBell)
        bellSound = BellSound(rawValue: UInt8(clamping: defaults.integer(forKey: Key.bellSound))) ?? .singingBowl
        savesToHealth = defaults.bool(forKey: Key.savesToHealth)
    }

    func save(to defaults: UserDefaults) {
        defaults.set(leftFrequency, forKey: Key.leftFrequency)
        defaults.set(rightFrequency, forKey: Key.rightFrequency)
        Self.save(secondPair, as: Key.secondPair, to: defaults)
        Self.save(thirdPair, as: Key.thirdPair, to: defaults)
        defaults.set(toneVolume, forKey: Key.toneVolume)
        defaults.set(noiseLevel, forKey: Key.noiseLevel)
        defaults.set(Int(noiseType.rawValue), forKey: Key.noiseType)
        defaults.set(timerMinutes, forKey: Key.timerMinutes)
        defaults.set(customTimerMinutes, forKey: Key.customTimerMinutes)
        defaults.set(Int(ending.rawValue), forKey: Key.ending)
        defaults.set(easesIn, forKey: Key.easesIn)
        defaults.set(startsWithBell, forKey: Key.startsWithBell)
        defaults.set(endsWithBell, forKey: Key.endsWithBell)
        defaults.set(Int(bellSound.rawValue), forKey: Key.bellSound)
        defaults.set(savesToHealth, forKey: Key.savesToHealth)
    }

    /// Off and never set, unless both frequencies are there.
    private static func extraPair(_ keys: PairKeys, in defaults: UserDefaults) -> ExtraPair {
        guard let left = number(keys.left, in: defaults), let right = number(keys.right, in: defaults) else {
            return ExtraPair()
        }
        return ExtraPair(TonePair(left: left, right: right), isOn: defaults.bool(forKey: keys.isOn))
    }

    /// Nil for a missing value, and also for one that isn't a number. UI tests
    /// use that to begin without the frequencies that an earlier test left behind.
    private static func number(_ key: String, in defaults: UserDefaults) -> Double? {
        let value = switch defaults.object(forKey: key) {
        case let number as Double: number
        // Launch arguments are always text.
        case let text as String: Double(text)
        default: Double?.none
        }
        return value?.isFinite == true ? value : nil
    }

    private static func save(_ pair: ExtraPair, as keys: PairKeys, to defaults: UserDefaults) {
        defaults.set(pair.isOn, forKey: keys.isOn)
        defaults.set(pair.tones?.left, forKey: keys.left)
        defaults.set(pair.tones?.right, forKey: keys.right)
    }
}
