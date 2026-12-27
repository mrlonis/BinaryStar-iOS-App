//
//  WaveDisplayTests.swift
//  BinaryStarTests
//

import SwiftUI
import Testing
import UIKit
@testable import BinaryStar

@MainActor
struct WaveDisplayTests {
    private let display = WaveDisplay(traces: WaveTraces(left: 200, right: 206), isPlaying: false)
    /// The waves alone at their smallest, with the space between them.
    private let smallest = 26.0 + 26 + 44 + 2 * 6

    private func height(offered: CGFloat) -> CGFloat {
        UIHostingController(rootView: display)
            .sizeThatFits(in: CGSize(width: 375, height: offered)).height
    }

    /// The three labels, each with 2 points below it.
    private var labels: CGFloat {
        let label = UIHostingController(rootView: Text("Left ear").font(.footnote))
        return 3 * (label.sizeThatFits(in: CGSize(width: 375, height: 1_000)).height + 2)
    }

    /// The left ear's label sits at the top left. Without it, the wave is up
    /// there instead, all the way to the right edge.
    ///
    /// Uses a real window, because `ImageRenderer` can't draw a timeline.
    private func hasLabels(offered: CGFloat) throws -> Bool {
        try hasLabels(display.frame(height: offered, alignment: .top))
    }

    private func hasLabels(_ view: some View) throws -> Bool {
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 375, height: 500)
        let host = UIHostingController(
            rootView: view.frame(maxHeight: .infinity, alignment: .top).ignoresSafeArea()
        )
        host.view.backgroundColor = .black
        window.rootViewController = host
        window.isHidden = false
        defer { window.isHidden = true }
        window.layoutIfNeeded()
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let picture = UIGraphicsImageRenderer(bounds: window.bounds, format: format).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        let image = try #require(picture.cgImage)
        var values = [UInt8](repeating: 0, count: image.width * image.height)
        let context = try #require(CGContext(
            data: &values, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width,
            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
        ))
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        func isDrawn(_ columns: Range<Int>, _ rows: Range<Int>) -> Bool {
            rows.contains { row in columns.contains { values[row * image.width + $0] > 60 } }
        }
        #expect(isDrawn(0..<100, 0..<40), "A label or a wave")
        // The largest text reaches past the middle.
        return !isDrawn(290..<375, 0..<12)
    }

    /// Each ear can grow by 12 points and the combined wave by 36.
    @Test func wavesFillSpareHeightUpToTheirLimits() {
        #expect(abs(height(offered: 0) - smallest) < 0.01, "The waves without their labels")
        #expect(abs(height(offered: 2_000) - (smallest + labels + 60)) < 0.01, "They stop at full size, with labels")
        // Including where the labels come and go.
        for offered in stride(from: smallest, through: smallest + labels + 60, by: 0.5) {
            #expect(abs(height(offered: offered) - offered) < 0.51, "They take what's offered")
        }
    }

    @Test func theLabelsShowOnceThereIsRoom() throws {
        for offered in [smallest, smallest + 20, smallest + labels - 1] {
            #expect(try !hasLabels(offered: offered), "At \(offered) points")
        }
        for offered in [smallest + labels, smallest + labels + 20, smallest + labels + 60, 400] {
            #expect(try hasLabels(offered: offered), "At \(offered) points")
        }
    }

    /// Text sizes above Large scroll instead, however little height there is.
    @Test(arguments: DynamicTypeSize.allCases.filter { $0 > .large })
    func theLabelsStayWhereNothingIsCompacted(textSize: DynamicTypeSize) throws {
        let rows = GrowingStack(spacing: 12, height: 50, compact: nil) { display }
        #expect(try hasLabels(rows.dynamicTypeSize(textSize)))
    }
}
