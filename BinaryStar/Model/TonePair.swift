//
//  TonePair.swift
//  BinaryStar
//

/// The two tones. `EaseIn` has where a session can begin them, `SessionEnding`
/// where the Wake ending takes them, and `ExtraPair` when two pairs are too close.
nonisolated struct TonePair: Equatable, Codable, Sendable {
    var left: Double
    var right: Double

    /// The nearest pair that's in range.
    var allowed: TonePair {
        TonePair(left: Frequency.allowed(left), right: Frequency.allowed(right))
    }

    /// The pair with a faster beat.
    ///
    /// The left ear stays put and the right moves further in the direction it's
    /// already offset. If that would leave the allowed range, the right stays
    /// put and the left moves the opposite way.
    func widened(to beat: Double) -> TonePair {
        // With no offset yet, the right ear moves up.
        let offset = right < left ? -beat : beat
        if Frequency.range.contains(left + offset) {
            return TonePair(left: left, right: left + offset)
        }
        return TonePair(left: right - offset, right: right)
    }

    /// The pair partway to `atWake`, or partway to `atEaseIn`.
    func moved(toWakeBy wakeAmount: Double, toEaseInBy easeInAmount: Double = 0) -> TonePair {
        let wake = atWake
        let easeIn = atEaseIn
        return TonePair(
            left: left + (wake.left - left) * wakeAmount + (easeIn.left - left) * easeInAmount,
            right: right + (wake.right - right) * wakeAmount + (easeIn.right - right) * easeInAmount
        )
    }
}

// MARK: - Text

nonisolated extension TonePair {
    var leftText: String { "Left \(Frequency.text(left))" }
    var rightText: String { "Right \(Frequency.text(right))" }
    /// Such as "Left 200 · Right 206".
    var text: String { "\(leftText) · \(rightText)" }
    /// For VoiceOver.
    var spokenText: String { "left \(Frequency.spokenText(left)), right \(Frequency.spokenText(right))" }
}
