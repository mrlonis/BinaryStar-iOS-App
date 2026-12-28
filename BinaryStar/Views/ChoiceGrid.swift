//
//  ChoiceGrid.swift
//  BinaryStar
//

import SwiftUI

/// Puts views in equal columns: as many as leave each view the width it needs, up
/// to a limit. Every row is as tall as the tallest view.
struct ChoiceGrid: Layout {
    var mostColumns = 4
    var spacing = 8.0

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.replacingUnspecifiedDimensions().width
        let cell = cell(width: width, subviews)
        let rows = (subviews.count + cell.columns - 1) / cell.columns
        return CGSize(width: width, height: Double(rows) * (cell.height + spacing) - spacing)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let cell = cell(width: bounds.width, subviews)
        for (index, subview) in subviews.enumerated() {
            let (row, column) = index.quotientAndRemainder(dividingBy: cell.columns)
            subview.place(
                at: CGPoint(
                    x: bounds.minX + Double(column) * (cell.width + spacing),
                    y: bounds.minY + Double(row) * (cell.height + spacing)
                ),
                proposal: ProposedViewSize(width: cell.width, height: cell.height)
            )
        }
    }

    private func cell(width: Double, _ subviews: Subviews) -> (columns: Int, width: Double, height: Double) {
        func cellWidth(_ columns: Int) -> Double { (width - Double(columns - 1) * spacing) / Double(columns) }
        let widest = subviews.map { $0.sizeThatFits(.unspecified).width }.max() ?? 0
        let columns = stride(from: mostColumns, to: 1, by: -1).first { cellWidth($0) >= widest } ?? 1
        let offer = ProposedViewSize(width: cellWidth(columns), height: nil)
        return (columns, cellWidth(columns), subviews.map { $0.sizeThatFits(offer).height }.max() ?? 0)
    }
}
