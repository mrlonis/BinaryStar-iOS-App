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

    /// Whether either ear would get two tones so close together that they throb or
    /// sound rough inside that ear, without any help from the other one.
    ///
    /// The ear sorts sound into bands, and two tones in one band disturb each
    /// other. A band is about 100 Hz wide for low tones. Above 500 Hz, it's 20% of
    /// the frequency in its middle, which is taken to be halfway between the tones.
    /// See https://ccrma.stanford.edu/~jos/bbt/Equivalent_Rectangular_Bandwidth.html
    func isClose(to other: TonePair) -> Bool {
        func isClose(_ tone: Double, _ other: Double) -> Bool {
            // In whole tenths, so that a tiny floating-point error can't turn 100 into 99.99.
            let tone = Frequency.tenths(tone), other = Frequency.tenths(other)
            let difference = abs(tone - other)
            // 20% of half the sum is a tenth of the sum.
            return difference < 1_000 || 10 * difference < tone + other
        }
        return isClose(left, other.left) || isClose(right, other.right)
    }

    /// The nearest place that isn't close to any of these pairs, or nil if there's none.
    ///
    /// Both ears move by the same amount, so the beat stays exactly the same. The
    /// left ear lands on a whole number of Hz. If two places are equally near,
    /// it's the higher one.
    func nearestClearSpot(from others: [TonePair]) -> TonePair? {
        // In whole tenths, which are exact.
        let start = Frequency.tenths(left)
        let offset = Frequency.tenths(right) - start
        func spot(at left: Int) -> TonePair {
            TonePair(left: Double(left) / 10, right: Double(left + offset) / 10)
        }
        let range = Frequency.tenths(Frequency.range.lowerBound)...Frequency.tenths(Frequency.range.upperBound)
        return stride(from: range.lowerBound, through: range.upperBound, by: 10)
            // Leaves out places that don't fit, because squeezing an ear into range would change the beat.
            .filter { range.contains($0 + offset) && !others.contains(where: spot(at: $0).isClose) }
            .min { (abs($0 - start), -$0) < (abs($1 - start), -$1) }
            .map(spot)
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

    /// Whether any pair has that warning.
    var hasAnyCloseTones: Bool { ExtraPair.Position.allCases.contains(where: hasCloseTones) }

    /// Where a pair with that warning could go to be clear of every other pair
    /// that's on. Nil without a warning, or if there's no such place.
    func clearSpot(for position: ExtraPair.Position) -> TonePair? {
        guard hasCloseTones(position), let pair = self[position].playing else { return nil }
        let others = ExtraPair.Position.allCases.filter { $0 != position }.compactMap { self[$0].playing }
        return pair.nearestClearSpot(from: [tones] + others)
    }

    /// Moves a pair to its clear spot, and returns it. Does nothing if there's none.
    @discardableResult mutating func moveToClearSpot(_ position: ExtraPair.Position) -> TonePair? {
        guard let spot = clearSpot(for: position) else { return nil }
        self[position] = ExtraPair(spot, isOn: true)
        return spot
    }
}
