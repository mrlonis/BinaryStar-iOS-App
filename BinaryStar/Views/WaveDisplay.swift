//
//  WaveDisplay.swift
//  BinaryStar
//

import SwiftUI

/// The left, right, and combined waves, drawn from edge to edge.
struct WaveDisplay: View {
    let traces: WaveTraces
    let isPlaying: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var scroller = Scroller()

    var body: some View {
        let isMoving = isPlaying && !reduceMotion && scenePhase == .active
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !isMoving)) { timeline in
            let scroll = scroller.scroll(at: timeline.date, isMoving: isMoving, showing: traces)
            TraceStack(spacing: 6) {
                trace("Left ear", color: .leftEar, heights: 26...38) { context, size in
                    drawTone(cycles: traces.leftCycles, phase: scroll.left, color: .leftEar, in: context, size: size)
                }
                trace("Right ear", color: .rightEar, heights: 26...38) { context, size in
                    drawTone(cycles: traces.rightCycles, phase: scroll.right, color: .rightEar, in: context, size: size)
                }
                trace("Combined, one second", color: .beat, heights: 44...80) { context, size in
                    drawCombined(scroll, in: context, size: size)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Left ear, right ear, and combined waves")
        .accessibilityValue(traces.spokenSummary)
        .accessibilityAddTraits(.isImage)
    }

    private func trace(
        _ title: String,
        color: Color,
        heights: ClosedRange<CGFloat>,
        draw: @escaping (GraphicsContext, CGSize) -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.footnote)
                .foregroundStyle(color)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, ContentView.margin)
            Canvas { context, size in draw(context, size) }
                .frame(minHeight: heights.lowerBound, maxHeight: heights.upperBound)
        }
    }

    private func drawTone(cycles: Double, phase: Double, color: Color, in context: GraphicsContext, size: CGSize) {
        let path = line(in: size) { WaveTraces.wave(at: $0, cycles: cycles, phase: phase) }
        context.stroke(path, with: .color(color), lineWidth: 1.5)
    }

    private func drawCombined(_ scroll: WaveScroll, in context: GraphicsContext, size: CGSize) {
        let top = line(in: size) { traces.envelope(at: $0, phase: scroll.swells) }
        var band = top
        // Mirrors the top edge to close the shape.
        band.addPath(top, transform: CGAffineTransform(scaleX: 1, y: -1).translatedBy(x: 0, y: -size.height))
        let wave = line(in: size) { position in
            traces.envelope(at: position, phase: scroll.swells)
                * WaveTraces.wave(at: position, cycles: WaveTraces.innerCycles, phase: scroll.inner)
        }
        context.stroke(wave, with: .color(.beat.opacity(0.55)), lineWidth: 1)
        context.stroke(band, with: .color(.beat), lineWidth: 1.5)
    }

    /// Plots heights from -1 to 1 across the full width.
    private func line(in size: CGSize, height: (Double) -> Double) -> Path {
        let inset = 1.0
        let middle = size.height / 2
        return Path { path in
            for x in stride(from: 0, through: size.width, by: 0.5) {
                let point = CGPoint(x: x, y: middle - height(x / size.width) * (middle - inset))
                if x == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
        }
    }

    /// Remembers the scroll position between frames.
    private final class Scroller {
        private var scroll = WaveScroll()
        private var lastDate: Date?

        func scroll(at date: Date, isMoving: Bool, showing traces: WaveTraces) -> WaveScroll {
            guard isMoving else {
                lastDate = nil
                return scroll
            }
            // The cap keeps a long gap between frames from causing a leap.
            let elapsed = lastDate.map { date.timeIntervalSince($0) } ?? 0
            scroll.advance(by: min(max(elapsed, 0), 0.1), showing: traces)
            lastDate = date
            return scroll
        }
    }
}

/// Stacks the traces at their smallest heights, then shares out any spare
/// height in proportion, so that they all reach full size together.
private struct TraceStack: Layout {
    let spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let heights = heights(in: proposal, of: subviews)
        return CGSize(
            width: proposal.replacingUnspecifiedDimensions().width,
            height: heights.reduce(0, +) + totalSpacing(subviews)
        )
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for (subview, height) in zip(subviews, heights(in: ProposedViewSize(bounds.size), of: subviews)) {
            subview.place(
                at: CGPoint(x: bounds.minX, y: y),
                proposal: ProposedViewSize(width: bounds.width, height: height)
            )
            y += height + spacing
        }
    }

    private func heights(in proposal: ProposedViewSize, of subviews: Subviews) -> [CGFloat] {
        func heights(offering height: CGFloat) -> [CGFloat] {
            subviews.map { $0.sizeThatFits(ProposedViewSize(width: proposal.width, height: height)).height }
        }
        let smallest = heights(offering: 0)
        let largest = heights(offering: .infinity)
        let room = largest.reduce(0, +) - smallest.reduce(0, +)
        guard room > 0, let available = proposal.height else { return smallest }

        let spare = available - smallest.reduce(0, +) - totalSpacing(subviews)
        let growth = min(max(spare / room, 0), 1)
        return zip(smallest, largest).map { $0 + ($1 - $0) * growth }
    }

    private func totalSpacing(_ subviews: Subviews) -> CGFloat {
        spacing * CGFloat(max(subviews.count - 1, 0))
    }
}
