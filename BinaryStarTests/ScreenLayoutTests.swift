//
//  ScreenLayoutTests.swift
//  BinaryStarTests
//

import SwiftUI
import Testing
import UIKit
@testable import BinaryStar

struct ScreenLayoutTests {
    @Test(arguments: [
        // Either side of 600 points wide.
        (599.0, 1000.0, ScreenLayout.phone), (599.5, 400, .phone), (600, 1000, .column), (600, 400, .column),
        // Either side of 700.
        (699, 500, .column), (699.5, 500, .column), (700, 500, .sideBySide),
        // Either side of square.
        (800, 799, .sideBySide), (800, 800, .column), (800, 801, .column), (700, 700, .column), (700, 699, .sideBySide),
        // The iPhone SE and 18 Pro Max, and the iPhone Duo folded and unfolded.
        (375, 667, .phone), (440, 956, .phone), (466, 678, .phone), (951, 669, .sideBySide),
        // The 11-inch and 13-inch iPads.
        (834, 1210, .column), (1210, 834, .sideBySide), (1032, 1376, .column), (1376, 1032, .sideBySide),
    ])
    func theWindowDecides(width: Double, height: Double, layout: ScreenLayout) {
        #expect(ScreenLayout(window: CGSize(width: width, height: height), textSize: .large) == layout)
    }

    @Test(arguments: DynamicTypeSize.allCases)
    func accessibilitySizesUseOneColumn(textSize: DynamicTypeSize) {
        func layout(_ width: Double, _ height: Double) -> ScreenLayout {
            ScreenLayout(window: CGSize(width: width, height: height), textSize: textSize)
        }
        #expect(layout(1210, 834) == (textSize.isAccessibilitySize ? .column : .sideBySide))
        #expect(layout(834, 1210) == .column)
        #expect(layout(402, 874) == .phone)
    }

    @Test func thePanelShrinksWithTheWindow() {
        #expect(ScreenLayout.panelWidth(inWindow: 1376) == 424, "It's never wider")
        #expect(ScreenLayout.panelWidth(inWindow: 1210) == 424)
        #expect((321..<424).contains(ScreenLayout.panelWidth(inWindow: 1000)))
        #expect(ScreenLayout.panelWidth(inWindow: 700) == 320, "It's never narrower")
    }
}

/// Inside `AudioAlertTests`, whose tests run one at a time. Its alerts can get lost
/// while another test puts a window in front of theirs.
extension AudioAlertTests {
    /// The real main screen, in a window of any size.
    @MainActor
    @Suite(.serialized)
    struct ResizingTests {
        private let player: Player
        private let window: UIWindow
        private let host: UIHostingController<ContentView>

        init() throws {
            let defaults = try #require(UserDefaults(suiteName: "ResizingTests-\(UUID().uuidString)"))
            player = Player(defaults: defaults, health: FakeHealth())
            let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
            window = UIWindow(windowScene: scene)
            host = UIHostingController(rootView: ContentView(
                player: player, favorites: Favorites(defaults: defaults), ageCheck: AgeCheck(defaults: defaults)
            ))
            window.rootViewController = host
        }

        private func resize(to size: CGSize) async throws {
            window.frame = CGRect(origin: .zero, size: size)
            window.isHidden = false
            window.layoutIfNeeded()
            try await Task.sleep(for: .milliseconds(150))
        }

        private func picture() throws -> Data {
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            let image = UIGraphicsImageRenderer(bounds: window.bounds, format: format).image { _ in
                window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
            }
            return try #require(image.cgImage?.dataProvider?.data as Data?)
        }

        /// If shrinking something made the room for it to grow back, the screen would
        /// flicker as an edge is dragged.
        @Test(arguments: [380.0, 620, 760])
        func theScreenSettlesAtEveryHeight(width: Double) async throws {
            defer { window.isHidden = true }
            var pictures: Set<Data> = []
            for height in stride(from: 460.0, through: 1100, by: 32) {
                try await resize(to: CGSize(width: width, height: height))
                let first = try picture()
                for _ in 0..<3 {
                    try await Task.sleep(for: .milliseconds(20))
                    #expect(try picture() == first, "It changes by itself at \(height) points")
                }
                pictures.insert(first)
            }
            #expect(pictures.count == 21, "The pictures aren't blank")
        }

        /// The layout depends only on the size, and not on the one before it.
        @Test(arguments: [CGSize(width: 380, height: 640), CGSize(width: 620, height: 900), CGSize(width: 760, height: 640)])
        func theSameSizeAlwaysLooksTheSame(size: CGSize) async throws {
            defer { window.isHidden = true }
            var pictures: Set<Data> = []
            for other in [CGSize(width: 390, height: 460), CGSize(width: 760, height: 1100), CGSize(width: 1210, height: 834)] {
                try await resize(to: other)
                let before = try picture()
                try await resize(to: size)
                let after = try picture()
                #expect(after != before)
                pictures.insert(after)
            }
            #expect(pictures.count == 1)
        }
    }
}
