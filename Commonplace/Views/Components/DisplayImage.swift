import CommonplaceCore
import CoreGraphics

/// Off-main-thread image decoding for full-screen display. Downsampled with ImageIO (design.md §13.4).
enum DisplayImage {
    static let maxPixelSize = 2400

    static func load(filename: String, store: ImageStore) async -> CGImage? {
        let size = maxPixelSize
        return try? await Task.detached(priority: .userInitiated) {
            try store.loadImage(filename: filename, maxPixelSize: size)
        }.value
    }

    /// A clip's region cropped from the full-resolution source, so small details stay sharp.
    static func crop(filename: String, rect: NormalizedRect, store: ImageStore) async -> CGImage? {
        try? await Task.detached(priority: .userInitiated) {
            try ClipService.cropImage(filename: filename, rect: rect, using: store)
        }.value
    }
}
