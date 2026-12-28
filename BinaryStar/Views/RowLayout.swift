//
//  RowLayout.swift
//  BinaryStar
//

import SwiftUI

extension AnyLayout {
    /// For a row whose parts are side by side at ordinary text sizes, and stacked
    /// at large ones. Each row decides for itself which sizes are large.
    static func row(isStacked: Bool, spacing: CGFloat? = nil) -> AnyLayout {
        isStacked ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout(spacing: spacing))
    }
}
