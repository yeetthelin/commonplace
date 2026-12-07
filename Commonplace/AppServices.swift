import CommonplaceCore
import Foundation
import OSLog
import SwiftData

/// App-wide services bound to the main context. One instance per app (ImportService must be unique).
@MainActor
@Observable
final class AppServices {
    let container: ModelContainer
    let imageStore: ImageStore
    let importService: ImportService
    let captureService: CaptureService
    let collections: CollectionService
    let notes: NoteService
    let clipService: ClipService
    let thumbnails: ThumbnailLoader

    @ObservationIgnored private let logger = Logger(subsystem: "Commonplace", category: "App")

    init(container: ModelContainer, imageStore: ImageStore, ocrService: any TextRecognizing = OCRService()) {
        self.container = container
        self.imageStore = imageStore
        self.importService = ImportService(
            context: container.mainContext, imageStore: imageStore, ocrService: ocrService
        )
        self.captureService = CaptureService(context: container.mainContext, imageStore: imageStore)
        self.collections = CollectionService(context: container.mainContext)
        self.notes = NoteService(context: container.mainContext)
        self.clipService = ClipService(context: container.mainContext, imageStore: imageStore, ocrService: ocrService)
        self.thumbnails = ThumbnailLoader(imageStore: imageStore)
    }

    /// Opens the shared App Group store. Throws instead of falling back to a private store.
    static func live() throws -> AppServices {
        try AppServices(container: makeModelContainer(), imageStore: ImageStore())
    }

    /// Runs OCR for captures saved by the share extension or interrupted by a previous quit.
    func reconcilePendingOCR() async {
        do {
            try await importService.processPendingOCR()
        } catch {
            logger.error("Pending OCR reconciliation failed: \(error.localizedDescription, privacy: .public)")
        }
    }
}
