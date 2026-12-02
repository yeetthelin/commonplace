import CoreGraphics
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers
import XCTest

enum TestImages {
    static func receipt() throws -> CGImage {
        let canvas = try XCTUnwrap(CGContext(
            data: nil, width: 800, height: 320, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ))
        canvas.setFillColor(CGColor(gray: 1, alpha: 1))
        canvas.fill(CGRect(x: 0, y: 0, width: 800, height: 320))

        let attributes = [
            kCTFontAttributeName: CTFontCreateWithName("Helvetica-Bold" as CFString, 48, nil),
            kCTForegroundColorAttributeName: CGColor(gray: 0, alpha: 1)
        ] as CFDictionary
        for (text, baseline) in [("COMMONPLACE RECEIPT", 232), ("SECOND LINE", 80)] {
            let string = try XCTUnwrap(CFAttributedStringCreate(nil, text as CFString, attributes))
            canvas.textPosition = CGPoint(x: 45, y: baseline)
            CTLineDraw(CTLineCreateWithAttributedString(string), canvas)
        }
        return try XCTUnwrap(canvas.makeImage())
    }

    static func encode(_ image: CGImage, as type: UTType = .png, properties: CFDictionary? = nil) throws -> Data {
        let data = NSMutableData()
        let destination = try XCTUnwrap(CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, properties)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
        return data as Data
    }
}
