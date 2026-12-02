import Foundation
import OSLog
import SwiftData

@MainActor
public struct CaptureService {
    public enum ServiceError: Error, Equatable {
        case unavailableCapture
    }

    private let context: ModelContext
    private let imageStore: ImageStore
    private let logger = Logger(subsystem: "CommonplaceCore", category: "Capture")

    public init(context: ModelContext, imageStore: ImageStore) {
        self.context = context
        self.imageStore = imageStore
    }

    /// Deletes the capture with its clips, notes, and memberships, then removes its image files.
    /// Files are removed only after the delete is saved, so a failed save never loses an image.
    public func deleteCapture(_ capture: Capture) throws {
        guard capture.modelContext === context, !capture.isDeleted else {
            throw ServiceError.unavailableCapture
        }
        let imageFilename = capture.imageFilename
        let thumbFilename = capture.thumbFilename

        context.delete(capture)
        do {
            try context.save()
        } catch {
            context.rollback()
            throw error
        }

        do {
            try imageStore.delete(imageFilename: imageFilename, thumbFilename: thumbFilename)
        } catch {
            logger.error("Deleted a capture but could not remove its image files.")
        }
    }
}
