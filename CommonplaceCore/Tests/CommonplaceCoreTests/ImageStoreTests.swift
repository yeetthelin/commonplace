import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers
import XCTest
@testable import CommonplaceCore

final class ImageStoreTests: XCTestCase {
    func testPreservesOriginalAndLoadsUprightImages() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = ImageStore(directory: directory)
        let data = try orientedJPEG()
        let result = try store.save(data: data)

        XCTAssertEqual(try Data(contentsOf: directory.appendingPathComponent(result.imageFilename)), data)
        XCTAssertEqual(result.width, 400)
        XCTAssertEqual(result.height, 800)

        let original = try store.loadImage(filename: result.imageFilename)
        XCTAssertEqual(original.width, 400)
        XCTAssertEqual(original.height, 800)

        let thumbnail = try store.loadImage(filename: result.thumbFilename)
        XCTAssertEqual(thumbnail.width, 300)
        XCTAssertEqual(thumbnail.height, 600)
        let preview = try store.loadImage(filename: result.imageFilename, maxPixelSize: 100)
        XCTAssertEqual(preview.width, 50)
        XCTAssertEqual(preview.height, 100)

        try store.delete(imageFilename: result.imageFilename, thumbFilename: result.thumbFilename)
        try store.delete(imageFilename: result.imageFilename, thumbFilename: result.thumbFilename)
        XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath: directory.path).isEmpty)
    }

    private func orientedJPEG() throws -> Data {
        let context = try XCTUnwrap(CGContext(
            data: nil, width: 800, height: 400, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ))
        let image = try XCTUnwrap(context.makeImage())
        let data = NSMutableData()
        let destination = try XCTUnwrap(CGImageDestinationCreateWithData(
            data, UTType.jpeg.identifier as CFString, 1, nil
        ))
        CGImageDestinationAddImage(destination, image, [kCGImagePropertyOrientation: 6] as CFDictionary)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
        return data as Data
    }
}
