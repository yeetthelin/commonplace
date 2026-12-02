import SwiftData
import XCTest
@testable import CommonplaceCore

final class ModelTests: XCTestCase {
    func testCollectionItemSetsExactlyOneTargetMatchingKind() throws {
        let container = try makeModelContainer(inMemory: true)
        let context = ModelContext(container)
        let collection = Collection(name: "Screenshots")
        let capture = makeCapture()
        let clip = makeClip(capture)
        let note = Note(body: "Standalone")

        for (index, target) in [CollectionItem.Target.capture(capture), .clip(clip), .note(note)].enumerated() {
            let item = try CollectionItem(collection: collection, target: target, sortIndex: index)
            context.insert(item)
        }
        try context.save()

        let readContext = ModelContext(container)
        let items = try readContext.fetch(FetchDescriptor<CollectionItem>(sortBy: [SortDescriptor(\.sortIndex)]))
        XCTAssertEqual(items.map(\.kind), [.capture, .clip, .note])
        XCTAssertEqual(items.map { $0.capture?.id }, [capture.id, nil, nil])
        XCTAssertEqual(items.map { $0.clip?.id }, [nil, clip.id, nil])
        XCTAssertEqual(items.map { $0.note?.id }, [nil, nil, note.id])
        XCTAssertTrue(items.allSatisfy { $0.collection?.id == collection.id })

        let annotation = Note(body: "Annotation", parent: .capture(capture))
        XCTAssertThrowsError(try CollectionItem(collection: collection, target: .note(annotation), sortIndex: 3)) {
            XCTAssertEqual($0 as? CollectionItem.ValidationError, .noteHasParent)
        }
    }

    func testDeletingCaptureCascadesThroughClipsNotesAndMemberships() throws {
        let container = try makeModelContainer(inMemory: true)
        let context = ModelContext(container)
        let capture = makeCapture()
        let clip = makeClip(capture)
        let collection = Collection(name: "References")
        context.insert(try CollectionItem(collection: collection, target: .capture(capture), sortIndex: 0))
        context.insert(try CollectionItem(collection: collection, target: .clip(clip), sortIndex: 1))
        context.insert(Note(body: "Capture annotation", parent: .capture(capture)))
        context.insert(Note(body: "Clip annotation", parent: .clip(clip)))
        try context.save()

        let deleteContext = ModelContext(container)
        let storedCapture = try XCTUnwrap(deleteContext.fetch(FetchDescriptor<Capture>()).first)
        XCTAssertEqual(storedCapture.clips.count, 1)
        XCTAssertEqual(storedCapture.notes.count, 1)
        XCTAssertEqual(storedCapture.items.count, 1)
        deleteContext.delete(storedCapture)
        try deleteContext.save()

        let readContext = ModelContext(container)
        XCTAssertEqual(try readContext.fetchCount(FetchDescriptor<Capture>()), 0)
        XCTAssertEqual(try readContext.fetchCount(FetchDescriptor<Clip>()), 0)
        XCTAssertEqual(try readContext.fetchCount(FetchDescriptor<Note>()), 0)
        XCTAssertEqual(try readContext.fetchCount(FetchDescriptor<CollectionItem>()), 0)
        let remainingCollection = try XCTUnwrap(readContext.fetch(FetchDescriptor<Collection>()).first)
        XCTAssertTrue(remainingCollection.items.isEmpty)
    }

    func testDeletingCollectionRemovesOnlyMemberships() throws {
        let container = try makeModelContainer(inMemory: true)
        let context = ModelContext(container)
        let capture = makeCapture()
        let clip = makeClip(capture)
        let collection = Collection(name: "References")
        let otherCollection = Collection(name: "Ideas")
        let note = Note(body: "Standalone")
        let annotation = Note(body: "Collection annotation", parent: .collection(collection))
        context.insert(try CollectionItem(collection: collection, target: .capture(capture), sortIndex: 0))
        context.insert(try CollectionItem(collection: collection, target: .clip(clip), sortIndex: 1))
        context.insert(try CollectionItem(collection: collection, target: .note(note), sortIndex: 2))
        context.insert(try CollectionItem(collection: otherCollection, target: .capture(capture), sortIndex: 0))
        context.insert(annotation)
        try context.save()

        let deleteContext = ModelContext(container)
        let storedCollection = try XCTUnwrap(deleteContext.fetch(FetchDescriptor<Collection>()).first { $0.id == collection.id })
        deleteContext.delete(storedCollection)
        try deleteContext.save()

        let readContext = ModelContext(container)
        XCTAssertEqual(try readContext.fetchCount(FetchDescriptor<Collection>()), 1)
        XCTAssertEqual(try readContext.fetchCount(FetchDescriptor<Clip>()), 1)
        let storedCapture = try XCTUnwrap(readContext.fetch(FetchDescriptor<Capture>()).first)
        XCTAssertEqual(storedCapture.items.map { $0.collection?.id }, [otherCollection.id])
        let items = try readContext.fetch(FetchDescriptor<CollectionItem>())
        XCTAssertEqual(items.count, 1)
        let notes = try readContext.fetch(FetchDescriptor<Note>())
        XCTAssertEqual(Set(notes.map(\.id)), Set([note.id, annotation.id]))
        XCTAssertTrue(notes.allSatisfy { $0.collection == nil && $0.items.isEmpty })
    }

    func testDeletingMembershipUpdatesBacklinks() throws {
        let container = try makeModelContainer(inMemory: true)
        let context = ModelContext(container)
        let capture = makeCapture()
        let collection = Collection(name: "References")
        let item = try CollectionItem(collection: collection, target: .capture(capture), sortIndex: 0)
        context.insert(item)
        try context.save()
        XCTAssertEqual(collection.items.count, 1)
        XCTAssertEqual(capture.items.count, 1)

        context.delete(item)
        try context.save()

        XCTAssertTrue(collection.items.isEmpty)
        XCTAssertTrue(capture.items.isEmpty)
        let readContext = ModelContext(container)
        let storedCollection = try XCTUnwrap(readContext.fetch(FetchDescriptor<Collection>()).first)
        let storedCapture = try XCTUnwrap(readContext.fetch(FetchDescriptor<Capture>()).first)
        XCTAssertTrue(storedCollection.items.isEmpty)
        XCTAssertTrue(storedCapture.items.isEmpty)
    }

    private func makeCapture() -> Capture {
        Capture(imageFilename: "original.png", thumbFilename: "thumbnail.jpg", pixelWidth: 100, pixelHeight: 200)
    }

    private func makeClip(_ capture: Capture) -> Clip {
        Clip(capture: capture, rect: NormalizedRect(x: 0.25, y: 0.25, width: 0.5, height: 0.5))
    }
}
