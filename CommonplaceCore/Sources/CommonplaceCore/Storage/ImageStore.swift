import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

public struct ImageStore: Sendable {
    public enum StorageError: Error {
        case invalidImage
        case thumbnailEncodingFailed
        case invalidFilename
    }

    private let directory: URL

    public init() throws {
        self.init(directory: try SharedContainer.url.appendingPathComponent("Captures", isDirectory: true))
    }

    public init(directory: URL) {
        self.directory = directory
    }

    public func save(data: Data) throws -> (imageFilename: String, thumbFilename: String, width: Int, height: Int) {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              CGImageSourceGetStatus(source) == .statusComplete,
              let type = CGImageSourceGetType(source),
              let ext = UTType(type as String)?.preferredFilenameExtension else {
            throw StorageError.invalidImage
        }

        let info = try imageInfo(source)
        let thumbnail = try transformedImage(source, maxPixelSize: 600)
        let thumbnailData = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            thumbnailData, UTType.jpeg.identifier as CFString, 1, nil
        ) else {
            throw StorageError.thumbnailEncodingFailed
        }
        CGImageDestinationAddImage(destination, thumbnail, [
            kCGImageDestinationLossyCompressionQuality: 0.85
        ] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else {
            throw StorageError.thumbnailEncodingFailed
        }

        let imageFilename = "\(UUID().uuidString).\(ext)"
        let thumbFilename = "\(UUID().uuidString).jpg"
        let imageURL = directory.appendingPathComponent(imageFilename)
        let thumbURL = directory.appendingPathComponent(thumbFilename)

        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try data.write(to: imageURL, options: .atomic)
        do {
            try (thumbnailData as Data).write(to: thumbURL, options: .atomic)
        } catch {
            try? FileManager.default.removeItem(at: imageURL)
            throw error
        }

        let swapsAxes = (5...8).contains(info.orientation)
        return (imageFilename, thumbFilename, swapsAxes ? info.height : info.width, swapsAxes ? info.width : info.height)
    }

    /// Loads an upright bitmap. Pass a pixel limit when loading for display.
    public func loadImage(filename: String, maxPixelSize: Int? = nil) throws -> CGImage {
        let url = try fileURL(filename: filename)
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else {
            throw StorageError.invalidImage
        }

        if let maxPixelSize {
            return try transformedImage(source, maxPixelSize: maxPixelSize)
        }
        let info = try imageInfo(source)
        if info.orientation != 1 {
            return try transformedImage(source, maxPixelSize: max(info.width, info.height))
        }
        guard let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            throw StorageError.invalidImage
        }
        return image
    }

    public func delete(imageFilename: String, thumbFilename: String) throws {
        let imageURL = try fileURL(filename: imageFilename)
        let thumbURL = try fileURL(filename: thumbFilename)
        for url in [imageURL, thumbURL] {
            do {
                try FileManager.default.removeItem(at: url)
            } catch let error as CocoaError where error.code == .fileNoSuchFile {
                continue
            }
        }
    }

    func capturedAt(from data: Data) -> Date? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let exif = properties[kCGImagePropertyExifDictionary] as? [CFString: Any],
              let timestamp = exif[kCGImagePropertyExifDateTimeOriginal] as? String else {
            return nil
        }

        let offset = exif[kCGImagePropertyExifOffsetTimeOriginal] as? String
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = offset == nil ? "yyyy:MM:dd HH:mm:ss" : "yyyy:MM:dd HH:mm:ssXXXXX"
        return formatter.date(from: timestamp + (offset ?? ""))
    }

    private func fileURL(filename: String) throws -> URL {
        guard !filename.isEmpty, filename != ".", filename != "..", !filename.contains("/") else {
            throw StorageError.invalidFilename
        }
        return directory.appendingPathComponent(filename)
    }

    private func imageInfo(_ source: CGImageSource) throws -> (width: Int, height: Int, orientation: Int) {
        guard let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int,
              width > 0, height > 0 else {
            throw StorageError.invalidImage
        }
        return (width, height, properties[kCGImagePropertyOrientation] as? Int ?? 1)
    }

    private func transformedImage(_ source: CGImageSource, maxPixelSize: Int) throws -> CGImage {
        guard maxPixelSize > 0,
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: maxPixelSize
              ] as CFDictionary) else {
            throw StorageError.invalidImage
        }
        return image
    }
}
