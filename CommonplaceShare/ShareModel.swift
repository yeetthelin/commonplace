import CommonplaceCore
import CoreGraphics
import Foundation
import OSLog
import SwiftData

/// State and persistence for the share extension. Every store access uses its own short-lived
/// `ModelContext` and saves before returning (design.md §8).
@MainActor
@Observable
final class ShareModel {
    enum Phase {
        case saving
        case preview(URL)
        case saved(thumbnail: CGImage?)
        case failed(message: String)
    }

    /// A collection the user can pick. `isNew` ones are only created if still selected on Done.
    struct CollectionOption: Identifiable, Hashable {
        let id: UUID
        let name: String
        let isNew: Bool
    }

    var phase: Phase = .saving
    var collections: [CollectionOption] = []
    var selected: Set<UUID> = []
    var noteText = ""
    var isNoteVisible = false
    /// Set when Done couldn't save the extras; the capture itself is already saved.
    var finishError: String?
    var savedPageURL: URL?

    @ObservationIgnored private var container: ModelContainer?
    @ObservationIgnored private var captureID: UUID?
    @ObservationIgnored private let logger = Logger(subsystem: "CommonplaceShare", category: "Share")

    var isSaved: Bool {
        if case .saved = phase { return true }
        return false
    }

    // MARK: Step 1: save immediately

    func save(_ items: [NSExtensionItem]) async {
        do {
            let payload = try await SharedItemLoader.load(from: items)
            if let image = payload.imageData {
                persist(image, sourceURL: payload.sourceURL)
            } else if let url = payload.sourceURL {
                phase = .preview(url)
            }
        } catch {
            phase = .failed(message: error.localizedDescription)
        }
    }

    func savePage(_ image: Data, sourceURL: URL) {
        guard case .preview = phase else { return }
        phase = .saving
        persist(image, sourceURL: sourceURL)
        if isSaved { savedPageURL = sourceURL }
    }

    private func persist(_ image: Data, sourceURL: URL?) {
        do {
            let container = try makeModelContainer()
            let imageStore = try ImageStore()
            let importer = ImportService(context: ModelContext(container), imageStore: imageStore, ocrMode: .deferred)
            let capture = try importer.importImage(data: image, sourceURL: sourceURL)
            self.container = container
            self.captureID = capture.id
            loadCollections()
            phase = .saved(thumbnail: thumbnail(imageStore, filename: capture.thumbFilename))
        } catch {
            logger.error("Share save failed: \(error.localizedDescription, privacy: .public)")
            phase = .failed(message: error.localizedDescription)
        }
    }

    // MARK: Post-save choices

    func toggle(_ option: CollectionOption) {
        if selected.contains(option.id) {
            selected.remove(option.id)
        } else {
            selected.insert(option.id)
        }
    }

    func addNewCollection(named rawName: String) {
        let name = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        let option = CollectionOption(id: UUID(), name: name, isNew: true)
        collections.append(option)
        selected.insert(option.id)
    }

    /// Files the capture into the selected collections and attaches the note.
    /// Returns false (and sets `finishError`) if something couldn't be saved.
    func commit() -> Bool {
        let note = noteText.trimmingCharacters(in: .whitespacesAndNewlines)
        let picked = collections.filter { selected.contains($0.id) }
        guard isSaved, let container, let captureID, !(picked.isEmpty && note.isEmpty) else { return true }

        let context = ModelContext(container)
        do {
            guard let capture = try fetch(Capture.self, id: captureID, in: context) else {
                finishError = "The screenshot is no longer in your library."
                return false
            }
            let service = CollectionService(context: context)
            for option in picked {
                let collection = option.isNew
                    ? try service.createCollection(name: option.name)
                    : try fetch(CommonplaceCore.Collection.self, id: option.id, in: context)
                // A collection deleted in the app meanwhile is skipped.
                guard let collection else { continue }
                try service.addItem(.capture(capture), to: collection)
            }
            if !note.isEmpty {
                try NoteService(context: context).addNote(body: note, to: .capture(capture))
            }
            return true
        } catch {
            logger.error("Saving share choices failed: \(error.localizedDescription, privacy: .public)")
            finishError = "Your collections or note couldn't be saved. The screenshot is in your Inbox."
            return false
        }
    }

    /// Saves the choices and marks the capture so the app opens the Clip Editor for it.
    /// Returns the hand-off URL, or nil if the choices couldn't be saved (the error is then shown).
    func prepareLift() -> URL? {
        guard isSaved, let container, let captureID, commit() else { return nil }
        let context = ModelContext(container)
        do {
            if let capture = try fetch(Capture.self, id: captureID, in: context) {
                try CaptureService(context: context, imageStore: try ImageStore()).requestClipOnOpen(capture)
            }
        } catch {
            // The URL still carries action=lift, so the app can set the flag itself if it opens.
            logger.error("Could not mark the capture for lifting: \(error.localizedDescription, privacy: .public)")
        }
        return DeepLink(captureID: captureID, lift: true).url
    }

    // MARK: Helpers

    private func loadCollections() {
        guard let container else { return }
        do {
            let descriptor = FetchDescriptor<CommonplaceCore.Collection>(sortBy: [SortDescriptor(\.name)])
            collections = try ModelContext(container).fetch(descriptor)
                .map { CollectionOption(id: $0.id, name: $0.name, isNew: false) }
        } catch {
            logger.error("Could not load collections for the share sheet.")
        }
    }

    private func fetch<T: PersistentModel>(_ type: T.Type, id: UUID, in context: ModelContext) throws -> T?
    where T: Identifiable, T.ID == UUID {
        var descriptor = FetchDescriptor<T>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }

    /// The stored ~600 px thumbnail, downsampled again for the sheet. Never decodes the original.
    private func thumbnail(_ imageStore: ImageStore, filename: String) -> CGImage? {
        do {
            return try imageStore.loadImage(filename: filename, maxPixelSize: 360)
        } catch {
            logger.error("Could not load the saved thumbnail for preview.")
            return nil
        }
    }
}
