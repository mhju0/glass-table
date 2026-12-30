// Copyright (c) 2026 Michael Ju (github.com/mhju0)
@testable import GlassTable
import GlassTableDrills
import SwiftUI
import XCTest

/// A term chip draws the longest of its names that fits. A shorter one drawn in the room of a
/// longer one starts some 20 points to the right of the text above it, and the accessibility audit
/// calls the longer one clipped.
@MainActor
final class GlossaryChipTests: XCTestCase {
    /// A question page on the narrowest iPhone.
    private let page: CGFloat = 339

    func testEveryChipShowsItsLongestNameFromTheLeadingEdge() throws {
        for size in DynamicTypeSize.allCases where size <= .xxxLarge {
            for language in [LearningLanguage.korean, .english] {
                for entry in GlossaryCatalog.entries {
                    let chip = GlossaryChip(term: entry.name.korean)
                        .environment(\.learningLanguage, language)
                        .environment(\.dynamicTypeSize, size)
                    let name = "\(entry.id), \(language), \(size)"
                    let shown = try edges(of: chip.frame(width: page, alignment: .leading))
                    // The room the whole name asks for, with nothing to choose between.
                    let whole = try edges(of: chip.fixedSize())
                    XCTAssertLessThan(shown.lowerBound, 1, name)
                    if whole.upperBound < page {
                        XCTAssertEqual(shown.upperBound, whole.upperBound, accuracy: 1, name)
                    } else {
                        XCTAssertLessThan(shown.upperBound, page, name)
                    }
                }
            }
        }
    }

    /// The first and the last painted point of the row through the middle.
    private func edges(of view: some View) throws -> ClosedRange<CGFloat> {
        let renderer = ImageRenderer(content: view)
        renderer.scale = 3
        let image = try XCTUnwrap(renderer.cgImage)
        var alpha = [UInt8](repeating: 0, count: image.width * image.height)
        let context = try XCTUnwrap(CGContext(data: &alpha, width: image.width, height: image.height,
                                              bitsPerComponent: 8, bytesPerRow: image.width,
                                              space: CGColorSpaceCreateDeviceGray(),
                                              bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue))
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        let row = alpha[(image.height / 2 * image.width)..<((image.height / 2 + 1) * image.width)]
        let first = try XCTUnwrap(row.firstIndex { $0 > 128 }), last = try XCTUnwrap(row.lastIndex { $0 > 128 })
        return CGFloat(first - row.startIndex) / 3 ... CGFloat(last - row.startIndex) / 3
    }
}
