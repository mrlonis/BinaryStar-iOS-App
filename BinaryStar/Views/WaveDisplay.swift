//
//  WaveDisplay.swift
//  BinaryStar
//

import SwiftUI

/// The left, right, and combined waves, drawn from edge to edge.
///
/// Each has a label above it, unless there isn't enough height for that.
struct WaveDisplay: View {
    let traces: WaveTraces
    let isPlaying: Bool
    var heights = Heights.phone
    /// Pass one in to go on from the same place when the waves move to another part of the screen.
    var scroller = Scroller()

    /// The shortest and tallest that the waves can be, without their labels.
    nonisolated struct Heights: Equatable {
        let ear: ClosedRange<CGFloat>
        let both: ClosedRange<CGFloat>

        static let phone = Heights(ear: 26...38, both: 44...80)
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        let isMoving = isPlaying && !reduceMotion && scenePhase == .active
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !isMoving)) { timeline in
            let scroll = scroller.scroll(at: timeline.date, isMoving: isMoving, showing: traces)
            // The layout decides, in one pass. Deciding with state instead would
            // flicker: hiding the labels makes the room to show them again.
            ViewThatFits(in: .vertical) {
                waves(scroll, labeled: true)
                waves(scroll, labeled: false)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Left ear, right ear, and combined waves")
        .accessibilityValue(traces.spokenSummary)
        .accessibilityAddTraits(.isImage)
    }

    private func waves(_ scroll: WaveScroll, labeled: Bool) -> some View {
        GrowingStack(spacing: 6) {
            trace(labeled ? "Left ear" : nil, color: .leftEar, heights: heights.ear) { context, size in
                drawTone(cycles: traces.leftCycles, phase: scroll.left, color: .leftEar, in: context, size: size)
            }
            trace(labeled ? "Right ear" : nil, color: .rightEar, heights: heights.ear) { context, size in
                drawTone(cycles: traces.rightCycles, phase: scroll.right, color: .rightEar, in: context, size: size)
            }
            trace(labeled ? "Both ears together, one second" : nil, color: .beat, heights: heights.both) { context, size in
                drawCombined(scroll, in: context, size: size)
            }
        }
    }

    private func trace(
        _ title: String?,
        color: Color,
        heights: ClosedRange<CGFloat>,
        draw: @escaping (GraphicsContext, CGSize) -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            if let title {
                Text(title)
                    .font(.footnote)
                    .foregroundStyle(color)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, ContentView.margin)
            }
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
    final class Scroller {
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
