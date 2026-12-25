//
//  ExtraPair.swift
//  BinaryStar
//

/// A second or third pair of tones, which remembers its frequencies while it's off.
nonisolated struct ExtraPair: Equatable, Sendable {
    /// Which pair it is. The first pair is the one on the main screen.
    enum Position: CaseIterable {
        case second, third

        /// Such as "Second pair".
        var name: String {
            switch self {
            case .second: "Second pair"
            case .third: "Third pair"
            }
        }
    }

    /// Nil until the pair is first switched on. Always in range.
    let tones: TonePair?
    let isOn: Bool

    /// Off, with nothing remembered.
    init() {
        self.init(nil, isOn: false)
    }

    /// A pair without frequencies can't be on.
    init(_ tones: TonePair?, isOn: Bool) {
        self.tones = tones?.allowed
        self.isOn = isOn && tones != nil
    }

    /// The tones to play. Nil while it's off.
    var playing: TonePair? { isOn ? tones : nil }

    func switched(on isOn: Bool) -> ExtraPair {
        ExtraPair(tones, isOn: isOn)
    }
}

nonisolated extension TonePair {
    var allowed: TonePair {
        TonePair(left: Frequency.allowed(left), right: Frequency.allowed(right))
    }

    /// Whether either ear would get two tones less than 100 Hz apart. Those can
    /// throb or sound rough inside that ear, without any help from the other one.
    func isClose(to other: TonePair) -> Bool {
        func isClose(_ tone: Double, _ other: Double) -> Bool {
            // In tenths, so that a tiny floating-point error can't turn 100 into 99.99.
            (abs(tone - other) * 10).rounded() < 1_000
        }
        return isClose(left, other.left) || isClose(right, other.right)
    }
}

nonisolated extension Settings {
    subscript(position: ExtraPair.Position) -> ExtraPair {
        get {
            switch position {
            case .second: secondPair
            case .third: thirdPair
            }
        }
        set {
            switch position {
            case .second: secondPair = newValue
            case .third: thirdPair = newValue
            }
        }
    }

    /// The extra pairs that are on, in order.
    var extraTones: [TonePair] {
        ExtraPair.Position.allCases.compactMap { self[$0].playing }
    }

    /// Every pair that's on, starting with the one on the main screen.
    var allTones: [TonePair] { [tones] + extraTones }

    /// A pair that has never been on gets its first frequencies here.
    mutating func switchPair(_ position: ExtraPair.Position, on isOn: Bool) {
        if isOn, self[position].tones == nil {
            self[position] = ExtraPair(startingTones, isOn: true)
        } else {
            self[position] = self[position].switched(on: isOn)
        }
    }

    /// The first pair's beat, a comfortable distance above or below the pairs that are on.
    private var startingTones: TonePair {
        let beat = Beat(tones)
        let offset = beat.frequency == 0 || beat.isTooFarApart ? 6 : tones.right - tones.left
        let choices = [300.0, 500, 100, 700].map { TonePair(left: $0, right: $0 + offset).allowed }
        return choices.first { choice in !allTones.contains(where: choice.isClose) } ?? choices[0]
    }

    /// Whether to warn about a pair's distance from the others. Two extra pairs
    /// that are close to each other get only one warning, on the third.
    func hasCloseTones(_ position: ExtraPair.Position) -> Bool {
        guard let pair = self[position].playing else { return false }
        let others = switch position {
        case .second: [tones]
        case .third: [tones] + [secondPair.playing].compactMap(\.self)
        }
        return others.contains(where: pair.isClose)
    }
}
