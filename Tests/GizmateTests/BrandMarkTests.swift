import AppKit
import XCTest
@testable import Gizmate

/// The flat mark is drawn in code: a wrong fill rule closes the eyes and leaves a blob.
final class BrandMarkTests: XCTestCase {
    /// Also the guard on `GizmateResources`: it fails when the bundle is not found.
    func testTheAppIconIsInTheBundle() {
        XCTAssertNotNil(BrandMark.appIcon)
    }

    func testTemplateMarkIsATemplateWithSaneProportions() throws {
        let mark = BrandMark.templateImage(height: 18)
        XCTAssertTrue(mark.isTemplate, "A coloured status item would vanish on a dark menu bar.")
        XCTAssertEqual(mark.size.height, 18, accuracy: 0.5)
        let ratio = mark.size.width / mark.size.height
        XCTAssertGreaterThan(ratio, 0.6)
        XCTAssertLessThan(ratio, 1.6)
    }

    func testEyeSlotsArePunchedThroughTheSilhouette() throws {
        let mark = BrandMark.templateImage(height: 128)
        let rep = try XCTUnwrap(mark.tiffRepresentation.flatMap(NSBitmapImageRep.init(data:)))
        let width = rep.pixelsWide, height = rep.pixelsHigh
        let data = try XCTUnwrap(rep.bitmapData)
        let samples = rep.samplesPerPixel

        func alpha(_ x: Int, _ y: Int) -> Int {
            Int(data[y * rep.bytesPerRow + x * samples + 3])
        }

        // Walk each row and count transparent runs that have opaque pixels on
        // both sides — those are holes rather than background. The eyes are the
        // only holes in the mark, so finding none means they were filled in.
        var rowsWithHoles = 0
        for y in 0..<height {
            var firstOpaque = -1, lastOpaque = -1
            for x in 0..<width where alpha(x, y) > 127 {
                if firstOpaque < 0 { firstOpaque = x }
                lastOpaque = x
            }
            guard firstOpaque >= 0, lastOpaque > firstOpaque else { continue }
            let hasHole = (firstOpaque...lastOpaque).contains { alpha($0, y) <= 127 }
            if hasHole { rowsWithHoles += 1 }
        }

        XCTAssertGreaterThan(
            rowsWithHoles, 0,
            "No enclosed transparent region — the eye slots were filled in, leaving a blob."
        )
        // The eyes are a small feature: mostly holes means the fill is inverted.
        XCTAssertLessThan(rowsWithHoles, height / 2)
    }
}
