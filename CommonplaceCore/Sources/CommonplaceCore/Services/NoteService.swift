import Foundation
import SwiftData

/// Annotation notes attached to a capture, clip, or collection.
/// Standalone notes inside a collection are created by `CollectionService.addStandaloneNote`.
@MainActor
public struct NoteService {
    public enum ServiceError: Error, Equatable {
        case emptyBody
        case unavailableModel
    }

    private let context: ModelContext

    public init(context: ModelContext) {
        self.context = context
    }

    @discardableResult
    public func addNote(body: String, to parent: Note.Parent) throws -> Note {
        switch parent {
        case .capture(let capture): try requireModel(capture)
        case .clip(let clip): try requireModel(clip)
        case .collection(let collection): try requireModel(collection)
        }
        let note = Note(body: try validated(body), parent: parent)
        context.insert(note)
        try save()
        return note
    }

    public func updateNote(_ note: Note, body: String) throws {
        try requireModel(note)
        note.body = try validated(body)
        try save()
    }

    public func deleteNote(_ note: Note) throws {
        try requireModel(note)
        context.delete(note)
        try save()
    }

    private func validated(_ body: String) throws -> String {
        let trimmed = body.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw ServiceError.emptyBody }
        return trimmed
    }

    private func requireModel(_ model: some PersistentModel) throws {
        guard model.modelContext === context, !model.isDeleted else {
            throw ServiceError.unavailableModel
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
