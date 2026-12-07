import CoreGraphics
import XCTest
@testable import CommonplaceCore

final class ClipGeometryTests: XCTestCase {
    func testLetterboxedDragClampsToDisplayedImage() throws {
        let frame = ClipGeometry.aspectFitFrame(
            imageSize: CGSize(width: 800, height: 400), in: CGRect(x: 20, y: 10, width: 400, height: 400)
        )
        XCTAssertEqual(frame, CGRect(x: 20, y: 110, width: 400, height: 200))

        let rect = try XCTUnwrap(ClipGeometry.normalizedRect(
            for: CGRect(x: 120, y: 60, width: 200, height: 150), in: frame
        ))
        XCTAssertEqual(rect, NormalizedRect(x: 0.25, y: 0, width: 0.5, height: 0.5))
        XCTAssertEqual(rect.frame(in: frame), CGRect(x: 120, y: 110, width: 200, height: 100))
        XCTAssertEqual(rect.pixelRect(width: 800, height: 400), CGRect(x: 200, y: 0, width: 400, height: 200))
        XCTAssertNil(ClipGeometry.normalizedRect(for: CGRect(x: 25, y: 25, width: 20, height: 20), in: frame))
    }

    func testSourceMapProjectionMatchesEditorSelectionAcrossViewportSizes() throws {
        let imageSize = CGSize(width: 400, height: 800)
        let editorBounds = CGRect(x: 0, y: 0, width: 400, height: 800)
        let editorImageFrame = ClipGeometry.aspectFitFrame(imageSize: imageSize, in: editorBounds)
        let selection = try XCTUnwrap(ClipGeometry.normalizedRect(
            for: CGRect(x: 200, y: 400, width: 100, height: 200), in: editorImageFrame
        ))

        let compactRow = CGRect(x: 0, y: 0, width: 180, height: 560)
        let compactImage = ClipGeometry.aspectFitFrame(imageSize: imageSize, in: compactRow)
        XCTAssertEqual(selection.frame(in: compactImage), CGRect(x: 90, y: 280, width: 45, height: 90))

        let wideRow = CGRect(x: 0, y: 0, width: 400, height: 560)
        let wideImage = ClipGeometry.aspectFitFrame(imageSize: imageSize, in: wideRow)
        XCTAssertEqual(selection.frame(in: wideImage), CGRect(x: 200, y: 280, width: 70, height: 140))
    }

    func testPixelCropIncludesTouchedPixelsAndStaysInsideSource() {
        let rect = NormalizedRect(x: 0.95, y: 0.84, width: 0.1, height: 0.5)
        XCTAssertEqual(rect.pixelRect(width: 20, height: 10), CGRect(x: 19, y: 8, width: 1, height: 2))
        XCTAssertNil(NormalizedRect(x: 0, y: 0, width: 0, height: 1).pixelRect(width: 20, height: 10))
    }
}
