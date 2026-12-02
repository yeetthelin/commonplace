import Foundation
import SwiftData

@MainActor
public struct CollectionService {
    public enum ServiceError: Error, Equatable {
        case duplicateItem
        case invalidMove
        case unavailableModel
    }

    private let context: ModelContext

    public init(context: ModelContext) {
        self.context = context
    }

    @discardableResult
    public func createCollection(name: String) throws -> Collection {
        let collection = Collection(name: name)
        context.insert(collection)
        try save()
        return collection
    }

    public func renameCollection(_ collection: Collection, to name: String) throws {
        try requireModel(collection)
        collection.name = name
        try save()
    }

    public func deleteCollection(_ collection: Collection) throws {
        try requireModel(collection)
        context.delete(collection)
        try save()
    }

    @discardableResult
    public func addItem(
        _ target: CollectionItem.Target, to collection: Collection, reason: String? = nil
    ) throws -> CollectionItem {
        switch target {
        case .capture(let capture): try requireModel(capture)
        case .clip(let clip): try requireModel(clip)
        case .note(let note): try requireModel(note)
        }
        let item = try insertItem(target, into: collection, reason: reason)
        try save()
        return item
    }

    @discardableResult
    public func addStandaloneNote(body: String, to collection: Collection, reason: String? = nil) throws -> Note {
        let note = Note(body: body)
        _ = try insertItem(.note(note), into: collection, reason: reason)
        try save()
        return note
    }

    public func removeItem(_ item: CollectionItem) throws {
        try requireModel(item)
        context.delete(item)
        try save()
    }

    public func updateNote(_ note: Note, body: String) throws {
        try requireModel(note)
        note.body = body
        try save()
    }

    public func setReason(_ reason: String?, for item: CollectionItem) throws {
        try requireModel(item)
        item.reason = reason
        try save()
    }

    public func moveItems(in collection: Collection, fromOffsets offsets: IndexSet, toOffset destination: Int) throws {
        try requireModel(collection)
        try OrderingService.move(
            OrderingService.orderedItems(in: collection), fromOffsets: offsets, toOffset: destination
        )
        try save()
    }

    /// Used by import to save the capture and its membership in a single transaction.
    func insertItem(
        _ target: CollectionItem.Target, into collection: Collection, reason: String? = nil
    ) throws -> CollectionItem {
        try requireModel(collection)
        let items = OrderingService.orderedItems(in: collection)
        let isDuplicate = items.contains { item in
            switch target {
            case .capture(let capture): item.capture?.id == capture.id
            case .clip(let clip): item.clip?.id == clip.id
            case .note(let note): item.note?.id == note.id
            }
        }
        guard !isDuplicate else { throw ServiceError.duplicateItem }

        let item = try CollectionItem(
            collection: collection, target: target, sortIndex: (items.last?.sortIndex ?? -1) + 1, reason: reason
        )
        context.insert(item)
        return item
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
