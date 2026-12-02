import XCTest
@testable import CommonplaceCore

final class NormalizedRectTests: XCTestCase {
    func testClampsRectangleToUnitSquare() {
        let rect = NormalizedRect(x: -0.25, y: 0.75, width: 0.75, height: 0.5)
        XCTAssertEqual(rect.x, 0)
        XCTAssertEqual(rect.y, 0.75)
        XCTAssertEqual(rect.width, 0.5)
        XCTAssertEqual(rect.height, 0.25)
    }

    func testOutsideAndInvertedRectanglesHaveNoArea() {
        let rect = NormalizedRect(x: 2, y: 0.25, width: 0.5, height: -0.25)
        XCTAssertEqual(rect.x, 1)
        XCTAssertEqual(rect.y, 0.25)
        XCTAssertEqual(rect.width, 0)
        XCTAssertEqual(rect.height, 0)
    }

    func testNonFiniteRectangleBecomesEmpty() {
        let rect = NormalizedRect(x: 0, y: 0, width: .infinity, height: 1)
        XCTAssertEqual(rect, NormalizedRect(x: 0, y: 0, width: 0, height: 0))
    }
}
