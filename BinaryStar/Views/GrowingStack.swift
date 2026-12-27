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
    /// The height to fill. Nil means whatever the stack is offered, but a
    /// scroll view offers no particular height.
    var height: CGFloat?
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

        var offer: CGFloat?
        var start = natural
        var spacing = spacing
        if let compact, total(natural, spacing: spacing) > available {
            offer = 0
            start = heights(offering: 0)
            spacing = compact.spacing
            available += compact.extraHeight
        }

        // A row that has shrunk can grow from there all the way to its full height.
        // One that can only shrink stays small, even if there's height to spare.
        let full = heights(offering: .infinity)
        let room = natural.indices.map { full[$0] > natural[$0] ? full[$0] - start[$0] : 0 }
        let totalRoom = room.reduce(0, +)
        let spare = max(available - total(start, spacing: spacing), 0)
        let growth = totalRoom > 0 ? min(spare / totalRoom, 1) : 0
        let rows = zip(start, room).map { height, room -> Row in
            let grown = height + room * growth
            return (room > 0 ? grown : offer, grown)
        }
        return (rows, spacing)
    }

    private func total(_ heights: [CGFloat], spacing: CGFloat) -> CGFloat {
        heights.reduce(0, +) + spacing * CGFloat(max(heights.count - 1, 0))
    }
}
