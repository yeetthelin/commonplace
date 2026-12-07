import Foundation
import UIKit
import UniformTypeIdentifiers

/// Pulls the shared image bytes (and a web URL shared alongside it, if any) out of the extension's input items.
enum SharedItemLoader {
    enum LoadError: LocalizedError {
        case noImage
        case unreadableImage

        var errorDescription: String? {
            switch self {
            case .noImage: return "Nothing to save. Share a single image."
            case .unreadableImage: return "Couldn't read the shared image."
            }
        }
    }

    struct Payload {
        let imageData: Data
        let sourceURL: URL?
    }

    static func load(from items: [NSExtensionItem]) async throws -> Payload {
        let providers = items.flatMap { $0.attachments ?? [] }
        guard let imageProvider = providers.first(where: { $0.hasItemConformingToTypeIdentifier(UTType.image.identifier) })
        else {
            throw LoadError.noImage
        }
        let data = try await imageData(from: imageProvider)
        let urlProviders = providers.filter { $0 !== imageProvider }
        return Payload(imageData: data, sourceURL: await webURL(from: urlProviders))
    }

    /// Prefers the original encoded bytes so nothing is decoded here. Falls back to `UIImage` → PNG
    /// for hosts (e.g. the screenshot editor) that only hand over an in-memory image.
    private static func imageData(from provider: NSItemProvider) async throws -> Data {
        let typeID = provider.registeredTypeIdentifiers.first { UTType($0)?.conforms(to: .image) == true }
            ?? UTType.image.identifier
        if let data = try? await loadData(provider, typeID: typeID), !data.isEmpty {
            return data
        }

        switch try await loadItem(provider, typeID: typeID) {
        case let data as Data where !data.isEmpty:
            return data
        case let url as URL where url.isFileURL:
            return try Data(contentsOf: url, options: .mappedIfSafe)
        case let image as UIImage:
            guard let png = image.pngData() else { throw LoadError.unreadableImage }
            return png
        default:
            throw LoadError.unreadableImage
        }
    }

    /// Best effort: the first non-file URL among the other attachments. Failures are ignored.
    private static func webURL(from providers: [NSItemProvider]) async -> URL? {
        for provider in providers where provider.hasItemConformingToTypeIdentifier(UTType.url.identifier) {
            if let url = try? await loadItem(provider, typeID: UTType.url.identifier) as? URL, !url.isFileURL {
                return url
            }
        }
        return nil
    }

    private static func loadData(_ provider: NSItemProvider, typeID: String) async throws -> Data {
        try await withCheckedThrowingContinuation { continuation in
            _ = provider.loadDataRepresentation(forTypeIdentifier: typeID) { data, error in
                if let data {
                    continuation.resume(returning: data)
                } else {
                    continuation.resume(throwing: error ?? LoadError.unreadableImage)
                }
            }
        }
    }

    private static func loadItem(_ provider: NSItemProvider, typeID: String) async throws -> NSSecureCoding {
        try await withCheckedThrowingContinuation { continuation in
            provider.loadItem(forTypeIdentifier: typeID, options: nil) { item, error in
                if let item {
                    continuation.resume(returning: item)
                } else {
                    continuation.resume(throwing: error ?? LoadError.unreadableImage)
                }
            }
        }
    }
}
