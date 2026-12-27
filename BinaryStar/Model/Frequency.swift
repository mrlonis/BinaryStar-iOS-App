//
//  Frequency.swift
//  BinaryStar
//

import Foundation

/// The rules for the frequencies a person can choose.
nonisolated enum Frequency {
    // Computed, because the audio thread uses it. See BinauralGenerator.
    static var range: ClosedRange<Double> { 40...1_000 }
    static let buttonStep = 0.5

    /// The nearest allowed value, to one decimal place.
    static func allowed(_ value: Double) -> Double {
        let tenths = (value * 10).rounded() / 10
        return min(max(tenths, range.lowerBound), range.upperBound)
    }

    /// The value in whole tenths of a Hz, for exact comparisons.
    static func tenths(_ value: Double) -> Int {
        Int((value * 10).rounded())
    }

    // The slider is logarithmic, like pitch: each octave gets the same width.
    // On an even scale, 40 to 200 Hz would be squeezed into the first sixth.

    /// 0 at the lowest frequency and 1 at the highest.
    static func sliderPosition(of frequency: Double) -> Double {
        log(frequency / range.lowerBound) / log(range.upperBound / range.lowerBound)
    }

    /// The whole number of Hz nearest to a slider position.
    static func value(atSliderPosition position: Double) -> Double {
        let value = range.lowerBound * pow(range.upperBound / range.lowerBound, position)
        return allowed(value.rounded())
    }

    /// Reads a typed frequency. One outside the range becomes the nearest limit.
    static func parse(_ text: String, locale: Locale = .current) -> Double? {
        Double(typed: text, locale: locale).map(allowed)
    }

    /// For the screen, such as "206.5".
    static func text(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...1)))
    }

    /// For VoiceOver, such as "206.5 hertz".
    static func spokenText(_ value: Double) -> String {
        Measurement(value: value, unit: UnitFrequency.hertz)
            .formatted(.measurement(width: .wide, usage: .asProvided, numberFormatStyle: .number.precision(.fractionLength(0...1))))
    }
}

nonisolated extension Double {
    /// Reads a typed number in the person's own format, such as "432.5" or "432,5".
    init?(typed text: String, locale: Locale) {
        let text = text.trimmingCharacters(in: .whitespaces)
        guard let value = try? Double(text, format: .number.locale(locale)), value.isFinite else { return nil }
        self = value
    }
}
