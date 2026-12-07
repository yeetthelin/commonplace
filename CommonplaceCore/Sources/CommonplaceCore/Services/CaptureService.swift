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

    /// Sets the user-entered title. Blank input clears it.
    public func setTitle(_ title: String?, for capture: Capture) throws {
        try requireCapture(capture)
        let trimmed = title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        capture.title = trimmed.isEmpty ? nil : trimmed
        try save()
    }

    /// Records that Capture Detail was opened (design.md §7.5).
    public func markOpened(_ capture: Capture, at date: Date = .now) throws {
        try requireCapture(capture)
        capture.lastOpenedAt = date
        try save()
    }

    public func capture(withID id: UUID) throws -> Capture? {
        var descriptor = FetchDescriptor<Capture>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }

    /// Asks the app to open the Clip Editor the next time this capture is shown (share extension hand-off).
    public func requestClipOnOpen(_ capture: Capture) throws {
        try requireCapture(capture)
        guard !capture.wantsClipOnOpen else { return }
        capture.wantsClipOnOpen = true
        try save()
    }

    /// Clears a pending Clip Editor request. Returns true if there was one, so the caller presents it once.
    public func consumeClipRequest(_ capture: Capture) throws -> Bool {
        try requireCapture(capture)
        guard capture.wantsClipOnOpen else { return false }
        capture.wantsClipOnOpen = false
        try save()
        return true
    }

    /// Deletes the capture with its clips, notes, and memberships, then removes its image files.
    /// Files are removed only after the delete is saved, so a failed save never loses an image.
    public func deleteCapture(_ capture: Capture) throws {
        try requireCapture(capture)
        let imageFilename = capture.imageFilename
        let thumbFilename = capture.thumbFilename

        context.delete(capture)
        try save()

        do {
            try imageStore.delete(imageFilename: imageFilename, thumbFilename: thumbFilename)
        } catch {
            logger.error("Deleted a capture but could not remove its image files.")
        }
    }

    private func requireCapture(_ capture: Capture) throws {
        guard capture.modelContext === context, !capture.isDeleted else {
            throw ServiceError.unavailableCapture
        }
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
