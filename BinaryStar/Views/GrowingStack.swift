//
//  GrowingStack.swift
//  BinaryStar
//

import SwiftUI

/// Stacks rows at their natural heights, then shares any spare height between
/// the rows that can grow, so that they all reach full size together.
struct GrowingStack: Layout {
    /// How to save space when the rows don't fit at their natural heights.
    struct Compact {
        let spacing: CGFloat
        /// Height that something outside the stack gives up at the same time.
        let extraHeight: CGFloat
    }

    let spacing: CGFloat
    /// The rows move apart up to this once they're all at full size and there's
    /// still height to spare. Nil keeps them at `spacing`.
    var maxSpacing: CGFloat?
    /// The height to fill. Nil means whatever the stack is offered, but a
    /// scroll view offers no particular height.
    var height: CGFloat?
    /// Tried before `compact`. Rows that can't grow, but have a smaller size, get
    /// the next one down.
    var medium: Compact?
    /// Rows that can shrink also do so. Nil leaves everything as it is.
    var compact: Compact?

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let plan = plan(for: proposal, subviews)
        return CGSize(
            width: proposal.replacingUnspecifiedDimensions().width,
            height: total(plan.rows.map(\.height), spacing: plan.spacing)
        )
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let plan = plan(for: proposal, subviews)
        var y = bounds.minY
        for (subview, row) in zip(subviews, plan.rows) {
            subview.place(
                at: CGPoint(x: bounds.minX, y: y),
                proposal: ProposedViewSize(width: bounds.width, height: row.offer)
            )
            y += row.height + plan.spacing
        }
    }

    /// The height to offer each row, and the height it then takes.
    private typealias Row = (offer: CGFloat?, height: CGFloat)

    private func plan(for proposal: ProposedViewSize, _ subviews: Subviews) -> (rows: [Row], spacing: CGFloat) {
        func heights(offering height: CGFloat?) -> [CGFloat] {
            subviews.map { $0.sizeThatFits(ProposedViewSize(width: proposal.width, height: height)).height }
        }
        let natural = heights(offering: nil)
        guard var available = height ?? proposal.height else { return (natural.map { (nil, $0) }, spacing) }

        let full = heights(offering: .infinity)
        let offered = available
        var offers = [CGFloat?](repeating: nil, count: natural.count)
        var start = natural
        var spacing = spacing
        if let medium, total(start, spacing: spacing) > available {
            for index in natural.indices where full[index] <= natural[index] {
                // Just too little for the present size.
                let offer = max(natural[index] - 1, 0)
                offers[index] = offer
                start[index] = subviews[index].sizeThatFits(ProposedViewSize(width: proposal.width, height: offer)).height
            }
            spacing = medium.spacing
            available = offered + medium.extraHeight
        }
        if let compact, total(start, spacing: spacing) > available {
            offers = offers.map { _ in 0 }
            start = heights(offering: 0)
            spacing = compact.spacing
            available = offered + compact.extraHeight
        }

        // A row that has shrunk can grow from there all the way to its full height.
        // One that can only shrink stays small, even if there's height to spare.
        let room = natural.indices.map { full[$0] > natural[$0] ? full[$0] - start[$0] : 0 }
        let totalRoom = room.reduce(0, +)
        let spare = max(available - total(start, spacing: spacing), 0)
        let growth = totalRoom > 0 ? min(spare / totalRoom, 1) : 0
        let rows = natural.indices.map { index -> Row in
            let grown = start[index] + room[index] * growth
            return (room[index] > 0 ? grown : offers[index], grown)
        }
        if let maxSpacing, !rows.isEmpty {
            // One share for each row, so that some is left below the last one too.
            let share = (available - total(rows.map(\.height), spacing: spacing)) / CGFloat(rows.count)
            spacing += min(max(share, 0), max(maxSpacing - spacing, 0))
        }
        return (rows, spacing)
    }

    private func total(_ heights: [CGFloat], spacing: CGFloat) -> CGFloat {
        heights.reduce(0, +) + spacing * CGFloat(max(heights.count - 1, 0))
    }
}
