import CoreGraphics
import Foundation
import ImageIO
import OSLog
import UniformTypeIdentifiers

/// Builds the one-way desktop Collection Map for a collection (design.md §14).
@MainActor
public struct MapExporter {
    private enum ImageJob: Sendable {
        case photo(key: String, filename: String)
        case clip(key: String, filename: String, rect: NormalizedRect)
    }

    nonisolated static let photoPixelSize = 1400
    nonisolated static let clipPixelSize = 600

    private let imageStore: ImageStore
    private let logger = Logger(subsystem: "CommonplaceCore", category: "MapExport")

    public init(imageStore: ImageStore) {
        self.imageStore = imageStore
    }

    /// `Receipts 2026.commonplace.html`, with path separators removed.
    public nonisolated static func filename(for collectionName: String) -> String {
        let cleaned = collectionName
            .components(separatedBy: CharacterSet(charactersIn: "/:\\"))
            .joined(separator: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return "\(cleaned.isEmpty ? "Collection" : cleaned).commonplace.html"
    }

    /// Renders the page. Images are decoded and encoded one at a time off the main actor.
    public func export(_ collection: Collection, exportedAt: Date = .now) async throws -> Data {
        let document = document(for: collection, exportedAt: exportedAt)
        let jobs = imageJobs(for: collection, document: document)
        let store = imageStore
        let images = await Task.detached(priority: .userInitiated) {
            Self.encodeImages(jobs, store: store)
        }.value
        if images.count < jobs.count {
            // The page shows a placeholder for any image key without bytes.
            logger.error("Some map images could not be encoded; their cards show placeholders.")
        }
        return Data(try MapHTML.render(document: document, images: images).utf8)
    }

    /// The map's nodes and links. Photos and clips come from the collection's items, plus every clip
    /// of each member photo and the source photo of each filed clip.
    public func document(for collection: Collection, exportedAt: Date = .now) -> MapDocument {
        var photos: [MapDocument.Photo] = []
        var clips: [MapDocument.Clip] = []
        var notes: [MapDocument.Note] = []
        var photoIndex: [UUID: Int] = [:]
        var clipIndex: [UUID: Int] = [:]

        func addPhoto(_ capture: Capture, reason: String?, isMember: Bool) {
            if let index = photoIndex[capture.id] {
                if isMember {
                    photos[index].isMember = true
                    photos[index].reason = reason
                }
                return
            }
            photoIndex[capture.id] = photos.count
            photos.append(MapDocument.Photo(
                id: capture.id, title: capture.title, reason: reason, isMember: isMember,
                width: capture.pixelWidth, height: capture.pixelHeight, imageKey: "p-\(capture.id.uuidString)"
            ))
        }

        func addClip(_ clip: Clip, reason: String?, isMember: Bool) {
            guard let capture = clip.capture else { return }
            if let index = clipIndex[clip.id] {
                if isMember {
                    clips[index].isMember = true
                    clips[index].reason = reason
                }
                return
            }
            clipIndex[clip.id] = clips.count
            let rect = clip.rect
            clips.append(MapDocument.Clip(
                id: clip.id, captureID: capture.id,
                rect: MapDocument.Rect(x: rect.x, y: rect.y, w: rect.width, h: rect.height),
                title: clip.title, reason: reason, isMember: isMember, imageKey: "c-\(clip.id.uuidString)"
            ))
        }

        let items = OrderingService.orderedItems(in: collection)
        for item in items {
            if let capture = item.capture {
                addPhoto(capture, reason: item.reason, isMember: true)
            } else if let clip = item.clip {
                addClip(clip, reason: item.reason, isMember: true)
                if let source = clip.capture { addPhoto(source, reason: nil, isMember: false) }
            } else if let note = item.note {
                notes.append(MapDocument.Note(id: note.id, body: note.body, parent: .init(kind: .standalone, id: nil)))
            }
        }

        let capturesOnMap = items.compactMap { $0.capture ?? $0.clip?.capture }
        for capture in capturesOnMap {
            for clip in capture.clips.sorted(by: { $0.createdAt < $1.createdAt }) {
                addClip(clip, reason: nil, isMember: false)
            }
        }

        func annotations(_ source: [Note], kind: MapDocument.Note.ParentKind, id: UUID?) -> [MapDocument.Note] {
            source.sorted { $0.createdAt < $1.createdAt }
                .map { MapDocument.Note(id: $0.id, body: $0.body, parent: .init(kind: kind, id: id)) }
        }
        notes += annotations(collection.notes, kind: .collection, id: nil)
        var seenCaptures = Set<UUID>()
        for capture in capturesOnMap where seenCaptures.insert(capture.id).inserted {
            notes += annotations(capture.notes, kind: .capture, id: capture.id)
            for clip in capture.clips {
                notes += annotations(clip.notes, kind: .clip, id: clip.id)
            }
        }

        return MapDocument(
            version: MapDocument.currentVersion,
            collection: .init(id: collection.id, name: collection.name, exportedAt: exportedAt),
            photos: photos, clips: clips, notes: notes, positions: [:]
        )
    }

    private func imageJobs(for collection: Collection, document: MapDocument) -> [ImageJob] {
        let captures = Dictionary(
            OrderingService.orderedItems(in: collection)
                .compactMap { $0.capture ?? $0.clip?.capture }
                .map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        var jobs: [ImageJob] = document.photos.compactMap { photo in
            guard let key = photo.imageKey, let capture = captures[photo.id] else { return nil }
            return .photo(key: key, filename: capture.imageFilename)
        }
        jobs += document.clips.compactMap { clip in
            guard let key = clip.imageKey, let capture = captures[clip.captureID] else { return nil }
            let rect = NormalizedRect(x: clip.rect.x, y: clip.rect.y, width: clip.rect.w, height: clip.rect.h)
            return .clip(key: key, filename: capture.imageFilename, rect: rect)
        }
        return jobs
    }

    private nonisolated static func encodeImages(_ jobs: [ImageJob], store: ImageStore) -> [String: Data] {
        var images: [String: Data] = [:]
        for job in jobs {
            autoreleasepool {
                switch job {
                case .photo(let key, let filename):
                    if let image = try? store.loadImage(filename: filename, maxPixelSize: photoPixelSize) {
                        images[key] = jpeg(image)
                    }
                case .clip(let key, let filename, let rect):
                    if let crop = try? ClipService.cropImage(filename: filename, rect: rect, using: store),
                       let small = downscaled(crop, maxPixelSize: clipPixelSize) {
                        images[key] = jpeg(small)
                    }
                }
            }
        }
        return images
    }

    private nonisolated static func downscaled(_ image: CGImage, maxPixelSize: Int) -> CGImage? {
        let scale = min(1, Double(maxPixelSize) / Double(max(image.width, image.height)))
        let width = max(1, Int((Double(image.width) * scale).rounded()))
        let height = max(1, Int((Double(image.height) * scale).rounded()))
        guard let canvas = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else { return nil }
        canvas.setFillColor(CGColor(gray: 1, alpha: 1))
        canvas.fill(CGRect(x: 0, y: 0, width: width, height: height))
        canvas.interpolationQuality = .high
        canvas.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return canvas.makeImage()
    }

    private nonisolated static func jpeg(_ image: CGImage) -> Data? {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil)
        else { return nil }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.8] as CFDictionary)
        return CGImageDestinationFinalize(destination) ? data as Data : nil
    }
}
