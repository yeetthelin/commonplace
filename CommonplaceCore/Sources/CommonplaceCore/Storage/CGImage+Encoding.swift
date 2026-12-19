import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

extension CGImage {
    /// Redraws into an independent buffer at most `maxPixelSize` on its longest side, never enlarging.
    /// Pass `opaque` to flatten transparency onto white.
    func downscaled(maxPixelSize: Int, opaque: Bool = false) -> CGImage? {
        let scale = min(1, Double(maxPixelSize) / Double(max(width, height)))
        let frame = CGRect(
            x: 0, y: 0,
            width: max(1, (Double(width) * scale).rounded()), height: max(1, (Double(height) * scale).rounded())
        )
        let alpha: CGImageAlphaInfo = opaque ? .noneSkipLast : .premultipliedLast
        guard let canvas = CGContext(
            data: nil, width: Int(frame.width), height: Int(frame.height), bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: alpha.rawValue
        ) else { return nil }
        if opaque {
            canvas.setFillColor(CGColor(gray: 1, alpha: 1))
            canvas.fill(frame)
        }
        canvas.interpolationQuality = .high
        canvas.draw(self, in: frame)
        return canvas.makeImage()
    }

    func jpegData(quality: Double) -> Data? {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil)
        else { return nil }
        CGImageDestinationAddImage(destination, self, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        return CGImageDestinationFinalize(destination) ? data as Data : nil
    }
}
