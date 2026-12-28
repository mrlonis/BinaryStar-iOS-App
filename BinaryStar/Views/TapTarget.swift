//
//  TapTarget.swift
//  BinaryStar
//

import SwiftUI

/// Reaches past a small control's edges to make it at least 44 points each
/// way. Unlike a frame or padding, this doesn't affect the layout.
nonisolated struct TapTarget: Shape {
    /// How large anything that's tapped should be, each way.
    static let minimumSize = 44.0

    func path(in rect: CGRect) -> Path {
        Path(rect.insetBy(
            dx: min(rect.width - Self.minimumSize, 0) / 2,
            dy: min(rect.height - Self.minimumSize, 0) / 2
        ))
    }
}
