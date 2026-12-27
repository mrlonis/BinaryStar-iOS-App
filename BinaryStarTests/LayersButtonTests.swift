//
//  LayersButtonTests.swift
//  BinaryStarTests
//

import SwiftUI
import Testing
import UIKit
@testable import BinaryStar

@MainActor
struct LayersButtonTests {
    /// Extra room on each side, to catch anything drawn outside the button.
    private static let margin = 20.0

    private func button(count: Int = 1, hasCloseTones: Bool, at size: DynamicTypeSize) -> some View {
        LayersButton(count: count, hasCloseTones: hasCloseTones) {}.dynamicTypeSize(size)
    }

    /// The button on black, with one pixel for each point.
    private func pixels(_ button: some View) throws -> (width: Int, values: [UInt32]) {
        let image = try #require(ImageRenderer(content: button.padding(Self.margin).background(.black)).cgImage)
        var values = [UInt32](repeating: 0, count: image.width * image.height)
        let context = try #require(CGContext(
            data: &values, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return (image.width, values)
    }

    /// Beside the button there's no spare room: the beat text can begin right at its edge.
    @Test(arguments: DynamicTypeSize.allCases)
    func theSignTakesNoRoom(size: DynamicTypeSize) throws {
        func area(hasCloseTones: Bool) -> CGSize {
            UIHostingController(rootView: button(hasCloseTones: hasCloseTones, at: size))
                .sizeThatFits(in: CGSize(width: 375, height: 1_000))
        }
        #expect(area(hasCloseTones: true) == area(hasCloseTones: false))

        let without = try pixels(button(hasCloseTones: false, at: size))
        let with = try pixels(button(hasCloseTones: true, at: size))
        try #require(without.width == with.width && without.values.count == with.values.count)
        let changed = with.values.indices.filter { with.values[$0] != without.values[$0] }
        try #require(!changed.isEmpty, "The sign shows")
        let columns = changed.map { $0 % with.width }, rows = changed.map { $0 / with.width }
        let height = with.values.count / with.width, margin = Int(Self.margin)
        for (places, length) in [(columns, with.width), (rows, height)] {
            #expect(places.min()! >= margin && places.max()! < length - margin, "It stays inside the button")
        }
        #expect(columns.min()! > with.width / 3 && rows.max()! < height * 2 / 3, "It's at the top right")
    }
}
