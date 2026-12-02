import CommonplaceCore
import CoreGraphics
import Foundation

/// Decodes stored thumbnails off the main thread and keeps them in a small in-memory cache.
@MainActor
final class ThumbnailLoader {
    private let imageStore: ImageStore
    private let cache = NSCache<NSString, CGImage>()

    init(imageStore: ImageStore) {
        self.imageStore = imageStore
        cache.totalCostLimit = 32 * 1024 * 1024
    }

    func cachedImage(filename: String) -> CGImage? {
        cache.object(forKey: filename as NSString)
    }

    func image(filename: String, maxPixelSize: Int = 600) async -> CGImage? {
        if let cached = cachedImage(filename: filename) { return cached }
        let store = imageStore
        let image = try? await Task.detached(priority: .userInitiated) {
            try store.loadImage(filename: filename, maxPixelSize: maxPixelSize)
        }.value
        if let image {
            cache.setObject(image, forKey: filename as NSString, cost: image.bytesPerRow * image.height)
        }
        return image
    }
}
