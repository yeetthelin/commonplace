import CoreGraphics
import XCTest
@testable import CommonplaceCore

final class SelectionGeometryTests: XCTestCase {
    /// A 400×200 image pillarboxed into a 400×400 view: frame (0, 100, 400, 200).
    private let frame = CGRect(x: 0, y: 100, width: 400, height: 200)

    func testDrawnRectWorksInAnyDirectionAndClampsToImage() {
        XCTAssertEqual(
            SelectionGeometry.drawn(from: CGPoint(x: 300, y: 250), to: CGPoint(x: 100, y: 150), in: frame),
            CGRect(x: 100, y: 150, width: 200, height: 100)
        )
        // Starting in the letterbox above the image clamps to the image's top edge.
        XCTAssertEqual(
            SelectionGeometry.drawn(from: CGPoint(x: -20, y: 40), to: CGPoint(x: 50, y: 160), in: frame),
            CGRect(x: 0, y: 100, width: 50, height: 60)
        )
    }

    func testMoveKeepsSizeAndStopsAtImageEdges() {
        let rect = CGRect(x: 100, y: 150, width: 100, height: 50)
        XCTAssertEqual(
            SelectionGeometry.moved(rect, by: CGSize(width: 20, height: 10), in: frame),
            CGRect(x: 120, y: 160, width: 100, height: 50)
        )
        XCTAssertEqual(
            SelectionGeometry.moved(rect, by: CGSize(width: 500, height: -500), in: frame),
            CGRect(x: 300, y: 100, width: 100, height: 50)
        )
    }

    func testResizeAnchorsOppositeCornerAndEnforcesMinimum() {
        let rect = CGRect(x: 100, y: 150, width: 100, height: 50)
        XCTAssertEqual(
            SelectionGeometry.resized(rect, corner: .bottomTrailing, to: CGPoint(x: 260, y: 280), in: frame),
            CGRect(x: 100, y: 150, width: 160, height: 130)
        )
        XCTAssertEqual(
            SelectionGeometry.resized(rect, corner: .topLeading, to: CGPoint(x: -50, y: 0), in: frame),
            CGRect(x: 0, y: 100, width: 200, height: 100)
        )
        // Dragging past the anchor stops at 2% of the image (8 × 4 points here).
        let collapsed = SelectionGeometry.resized(rect, corner: .topLeading, to: CGPoint(x: 400, y: 300), in: frame)
        XCTAssertEqual(collapsed, CGRect(x: 192, y: 196, width: 8, height: 4))
        let normalized = ClipGeometry.normalizedRect(for: collapsed, in: frame)
        XCTAssertEqual(normalized?.width ?? 0, 0.02, accuracy: 1e-9)
        XCTAssertEqual(normalized?.height ?? 0, 0.02, accuracy: 1e-9)
    }

    func testCornerHitTestingPicksNearestHandleWithinTolerance() {
        let rect = CGRect(x: 100, y: 150, width: 100, height: 50)
        XCTAssertEqual(SelectionGeometry.corner(near: CGPoint(x: 195, y: 205), of: rect, tolerance: 22), .bottomTrailing)
        XCTAssertEqual(SelectionGeometry.corner(near: CGPoint(x: 90, y: 140), of: rect, tolerance: 22), .topLeading)
        XCTAssertNil(SelectionGeometry.corner(near: CGPoint(x: 150, y: 175), of: rect, tolerance: 22))
    }
}
