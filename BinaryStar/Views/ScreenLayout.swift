//
//  ScreenLayout.swift
//  BinaryStar
//

import SwiftUI

/// How the main screen is arranged. It depends on the size of the window and of
/// the text, and never on the kind of device, because a window on an iPad can be
/// any size and changes while the app runs.
nonisolated enum ScreenLayout {
    /// The iPhone's, for any narrow window.
    case phone
    /// The same order with more room.
    case column
    /// The beat, the waves, and Play on the left, and the controls in a panel on the right.
    case sideBySide

    /// - Parameter window: All of the window, with its safe areas.
    init(window: CGSize, textSize: DynamicTypeSize) {
        if window.width < 600 {
            self = .phone
        } else if window.width >= 700, window.width > window.height, !textSize.isAccessibilitySize {
            self = .sideBySide
        } else {
            self = .column
        }
    }

    var isPhone: Bool { self == .phone }
    var isSideBySide: Bool { self == .sideBySide }

    /// How far the buttons in the corners are from the edges.
    var buttonMargin: Double { isPhone ? 8 : 24 }

    var waveHeights: WaveDisplay.Heights {
        switch self {
        case .phone: .phone
        case .column: .init(ear: 26...64, both: 44...150)
        case .sideBySide: .init(ear: 26...78, both: 44...184)
        }
    }

    // MARK: - Panel

    /// Between the panel and the edges of the window.
    static let panelMargin = 16.0

    /// As much of the window as on an 11-inch iPad on its side, which is 1210 points wide.
    static func panelWidth(inWindow width: Double) -> Double {
        min(max(width * 424 / 1210, 320), 424)
    }

    // MARK: - Fit

    /// How large the beat, the Play button, and the spacing are. A phone starts
    /// at `regular`, and other windows at `large`.
    enum Fit {
        case large, regular, compact

        var playSize: Double {
            switch self {
            case .large: PlayButton.largeSize
            case .regular: PlayButton.regularSize
            case .compact: PlayButton.compactSize
            }
        }
    }

    var largestFit: Fit { isPhone ? .regular : .large }

    /// The fit that a `GrowingStack` chose, from how much taller it is than the
    /// height that the largest Play button leaves.
    ///
    /// Each smaller fit fills the height that the smaller button gives up, or
    /// overflows. So the result never depends on the button's present size, and
    /// can't switch back and forth.
    func fit(overflow: Double) -> Fit {
        if isPhone { return overflow > 0.5 ? .compact : .regular }
        let toRegular = PlayButton.largeSize - PlayButton.regularSize
        let toCompact = PlayButton.largeSize - PlayButton.compactSize
        // Halfway, because the system rounds heights to whole pixels.
        if overflow > (toRegular + toCompact) / 2 { return .compact }
        return overflow > toRegular / 2 ? .regular : .large
    }
}
