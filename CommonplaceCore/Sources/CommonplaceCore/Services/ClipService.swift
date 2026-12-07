import CoreGraphics
import Foundation
import SwiftData

@MainActor
public final class ClipService {
    public enum ServiceError: Error, Equatable {
        case regionTooSmall
        case cropFailed
        case unavailableCapture
        case unavailableClip
    }

    private let context: ModelContext
    private let imageStore: ImageStore
    private let ocrService: any TextRecognizing
    private let thumbnails = NSCache<NSString, CGImage>()

    public init(context: ModelContext, imageStore: ImageStore, ocrService: any TextRecognizing = OCRService()) {
        self.context = context
        self.imageStore = imageStore
        self.ocrService = ocrService
        thumbnails.totalCostLimit = 24 * 1024 * 1024
    }

    @discardableResult
    public func createClip(from capture: Capture, rect: NormalizedRect) async throws -> Clip {
        guard rect.width >= 0.02, rect.height >= 0.02 else { throw ServiceError.regionTooSmall }
        guard capture.modelContext === context, !capture.isDeleted else { throw ServiceError.unavailableCapture }

        let captureID = capture.id
        let filename = capture.imageFilename
        let imageStore = self.imageStore
        let selection = try await Task.detached(priority: .userInitiated) {
            try Self.cropImage(filename: filename, rect: rect, using: imageStore)
        }.value

        var captureFetch = FetchDescriptor<Capture>(predicate: #Predicate { $0.id == captureID })
        captureFetch.fetchLimit = 1
        guard let source = try context.fetch(captureFetch).first, source.imageFilename == filename else {
            throw ServiceError.unavailableCapture
        }
        let clip = Clip(capture: source, rect: rect)
        context.insert(clip)
        try save()

        let id = clip.id
        let text = try? await ocrService.recognizeText(in: selection)
        var clipFetch = FetchDescriptor<Clip>(predicate: #Predicate { $0.id == id })
        clipFetch.fetchLimit = 1
        guard let storedClip = try context.fetch(clipFetch).first else { throw ServiceError.unavailableClip }
        if let text {
            storedClip.ocrText = text
            try save()
        }
        return storedClip
    }

    /// Sets the user-entered title. Blank input clears it.
    public func setTitle(_ title: String?, for clip: Clip) throws {
        try requireClip(clip)
        let trimmed = title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        clip.title = trimmed.isEmpty ? nil : trimmed
        try save()
    }

    /// Deletes the clip with its notes and memberships. The source capture is untouched.
    public func deleteClip(_ clip: Clip) throws {
        try requireClip(clip)
        let key = clip.id.uuidString
        context.delete(clip)
        try save()
        // Cached thumbnails are keyed "<id>/<size>"; drop the common sizes.
        for size in [120, 320, 1200] { thumbnails.removeObject(forKey: "\(key)/\(size)" as NSString) }
    }

    public func cropImage(capture: Capture, rect: NormalizedRect) throws -> CGImage {
        try Self.cropImage(filename: capture.imageFilename, rect: rect, using: imageStore)
    }

    public func thumbnail(for clip: Clip, maxPixelSize: Int = 320) throws -> CGImage {
        guard let capture = clip.capture else { throw ServiceError.unavailableCapture }
        guard maxPixelSize > 0 else { throw ServiceError.cropFailed }

        let key = "\(clip.id.uuidString)/\(maxPixelSize)" as NSString
        if let cached = thumbnails.object(forKey: key) { return cached }

        let cropped = try cropImage(capture: capture, rect: clip.rect)
        let scale = min(1, Double(maxPixelSize) / Double(max(cropped.width, cropped.height)))
        let width = max(1, Int((Double(cropped.width) * scale).rounded()))
        let height = max(1, Int((Double(cropped.height) * scale).rounded()))
        // Render into an independent buffer so the cache never retains a full source bitmap.
        guard let canvas = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { throw ServiceError.cropFailed }
        canvas.interpolationQuality = .high
        canvas.draw(cropped, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let thumbnail = canvas.makeImage() else { throw ServiceError.cropFailed }

        thumbnails.setObject(thumbnail, forKey: key, cost: thumbnail.bytesPerRow * thumbnail.height)
        return thumbnail
    }

    /// Full-resolution crop that can run off the main actor (decoding the source is expensive).
    public nonisolated static func cropImage(filename: String, rect: NormalizedRect, using store: ImageStore) throws -> CGImage {
        let source = try store.loadImage(filename: filename)
        guard let pixels = rect.pixelRect(width: source.width, height: source.height),
              let cropped = source.cropping(to: pixels) else { throw ServiceError.cropFailed }
        return cropped
    }

    private func requireClip(_ clip: Clip) throws {
        guard clip.modelContext === context, !clip.isDeleted else { throw ServiceError.unavailableClip }
    }

    private func save() throws {
        do {
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }
}
