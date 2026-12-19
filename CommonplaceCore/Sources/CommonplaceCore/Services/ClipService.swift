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
        guard rect.meetsMinimumSize else { throw ServiceError.regionTooSmall }
        guard capture.modelContext === context, !capture.isDeleted else { throw ServiceError.unavailableCapture }

        let captureID = capture.id
        let filename = capture.imageFilename
        let imageStore = self.imageStore
        let selection = try await Task.detached(priority: .userInitiated) {
            try Self.cropImage(filename: filename, rect: rect, using: imageStore)
        }.value

        guard let source = try context.capture(withID: captureID), source.imageFilename == filename else {
            throw ServiceError.unavailableCapture
        }
        let clip = Clip(capture: source, rect: rect)
        context.insert(clip)
        try context.saveOrRollback()

        let id = clip.id
        let text = try? await ocrService.recognizeText(in: selection)
        var clipFetch = FetchDescriptor<Clip>(predicate: #Predicate { $0.id == id })
        clipFetch.fetchLimit = 1
        guard let storedClip = try context.fetch(clipFetch).first else { throw ServiceError.unavailableClip }
        if let text {
            storedClip.ocrText = text
            try context.saveOrRollback()
        }
        return storedClip
    }

    /// Sets the user-entered title. Blank input clears it.
    public func setTitle(_ title: String?, for clip: Clip) throws {
        try requireClip(clip)
        let trimmed = title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        clip.title = trimmed.isEmpty ? nil : trimmed
        try context.saveOrRollback()
    }

    /// Deletes the clip with its notes and memberships. The source capture is untouched.
    public func deleteClip(_ clip: Clip) throws {
        try requireClip(clip)
        let key = clip.id.uuidString
        context.delete(clip)
        try context.saveOrRollback()
        // Cached thumbnails are keyed "<id>/<size>"; drop the sizes the app uses.
        for size in [120, 320] { thumbnails.removeObject(forKey: "\(key)/\(size)" as NSString) }
    }

    public func thumbnail(for clip: Clip, maxPixelSize: Int = 320) throws -> CGImage {
        guard let capture = clip.capture else { throw ServiceError.unavailableCapture }
        guard maxPixelSize > 0 else { throw ServiceError.cropFailed }

        let key = "\(clip.id.uuidString)/\(maxPixelSize)" as NSString
        if let cached = thumbnails.object(forKey: key) { return cached }

        let cropped = try Self.cropImage(filename: capture.imageFilename, rect: clip.rect, using: imageStore)
        // Rendered into an independent buffer so the cache never retains a full source bitmap.
        guard let thumbnail = cropped.downscaled(maxPixelSize: maxPixelSize) else { throw ServiceError.cropFailed }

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
}
