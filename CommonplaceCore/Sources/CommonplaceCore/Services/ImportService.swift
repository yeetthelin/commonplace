import Foundation
import OSLog
import SwiftData

@MainActor
public final class ImportService {
    public enum OCRMode {
        case automatic
        case deferred
    }

    private let context: ModelContext
    private let imageStore: ImageStore
    private let ocrService: any TextRecognizing
    private let ocrMode: OCRMode
    private let logger = Logger(subsystem: "CommonplaceCore", category: "Import")

    private var ocrJobs: [UUID: Task<Void, Error>] = [:]
    private var lastScheduledID: UUID?

    /// Keep one instance for the app's context. The share extension uses deferred OCR.
    public init(
        context: ModelContext, imageStore: ImageStore, ocrService: any TextRecognizing = OCRService(),
        ocrMode: OCRMode = .automatic
    ) {
        self.context = context
        self.imageStore = imageStore
        self.ocrService = ocrService
        self.ocrMode = ocrMode
    }

    @discardableResult
    public func importImage(
        data: Data, sourceApp: String? = nil, sourceURL: URL? = nil, collection: Collection? = nil,
        capturedAt: Date? = nil
    ) throws -> Capture {
        let files = try imageStore.save(data: data)
        let capture = Capture(
            imageFilename: files.imageFilename, thumbFilename: files.thumbFilename,
            pixelWidth: files.width, pixelHeight: files.height,
            capturedAt: capturedAt ?? imageStore.capturedAt(from: data),
            sourceApp: sourceApp, sourceURL: sourceURL
        )

        do {
            context.insert(capture)
            if let collection {
                _ = try CollectionService(context: context).insertItem(.capture(capture), into: collection)
            }
            try save()
        } catch {
            if capture.modelContext === context {
                context.delete(capture)
            }
            do {
                try imageStore.delete(imageFilename: files.imageFilename, thumbFilename: files.thumbFilename)
            } catch {
                logger.error("Could not remove image files after a failed import.")
            }
            throw error
        }

        if ocrMode == .automatic {
            let job = scheduleOCR(for: capture.id, retryFailures: false)
            Task {
                do {
                    try await job.value
                } catch {
                    logger.error("Could not save OCR results. Pending work will be reconciled on foreground.")
                }
            }
        }
        return capture
    }

    public func processPendingOCR() async throws {
        guard ocrMode == .automatic else { return }
        let captures = try context.fetch(FetchDescriptor<Capture>(sortBy: [SortDescriptor(\.importedAt)]))
        let ids = captures.filter { $0.ocrStatus == .pending || ($0.ocrStatus == .failed && !$0.ocrRetryAttempted) }
            .map(\.id)
        for id in ids {
            try await scheduleOCR(for: id, retryFailures: true).value
        }
    }

    private func scheduleOCR(for id: UUID, retryFailures: Bool) -> Task<Void, Error> {
        if let current = ocrJobs[id] { return current }

        // Only one full image per service is decoded for OCR at a time.
        let preceding = lastScheduledID.flatMap { ocrJobs[$0] }
        let job = Task {
            _ = await preceding?.result
            defer {
                ocrJobs[id] = nil
                if lastScheduledID == id {
                    lastScheduledID = nil
                }
            }
            try await recognizeCapture(id, retryFailures: retryFailures)
        }
        ocrJobs[id] = job
        lastScheduledID = id
        return job
    }

    private func recognizeCapture(_ id: UUID, retryFailures: Bool) async throws {
        guard let capture = try findCapture(id) else { return }
        let isRetry = capture.ocrStatus == .failed
        if isRetry {
            guard retryFailures, !capture.ocrRetryAttempted else { return }
        } else {
            guard capture.ocrStatus == .pending else { return }
        }

        let filename = capture.imageFilename
        let imageStore = self.imageStore
        let ocrService = self.ocrService
        let result = await Task.detached(priority: .utility) {
            let image = try imageStore.loadImage(filename: filename)
            return try await ocrService.recognizeText(in: image)
        }.result

        guard let stored = try findCapture(id), stored.imageFilename == filename, stored.ocrStatus != .done else {
            return
        }

        if isRetry {
            stored.ocrRetryAttempted = true
        }
        switch result {
        case .success(let text):
            stored.ocrText = text
            stored.ocrStatus = .done
        case .failure:
            stored.ocrStatus = .failed
        }
        try save()
    }

    private func findCapture(_ id: UUID) throws -> Capture? {
        var descriptor = FetchDescriptor<Capture>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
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
