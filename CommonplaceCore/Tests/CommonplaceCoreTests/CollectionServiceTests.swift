import Foundation
import SwiftData
import XCTest
@testable import CommonplaceCore

final class CollectionServiceTests: XCTestCase {
    @MainActor
    func testMovesUseOriginalOffsetsAndPersistContiguousOrder() async throws {
        let container = try makeModelContainer(inMemory: true)
        let context = ModelContext(container)
        let service = CollectionService(context: context)
        let collection = try service.createCollection(name: "References")
        for body in ["A", "B", "C", "D", "E", "F"] {
            try service.addStandaloneNote(body: body, to: collection)
        }
        let c = try XCTUnwrap(OrderingService.orderedItems(in: collection).first { $0.note?.body == "C" })
        try service.removeItem(c)

        XCTAssertEqual(OrderingService.orderedItems(in: collection).map(\.sortIndex), [0, 1, 3, 4, 5])
        try service.moveItems(in: collection, fromOffsets: IndexSet([1, 3]), toOffset: 5)

        let readContext = ModelContext(container)
        let stored = try XCTUnwrap(readContext.fetch(FetchDescriptor<Collection>()).first)
        let ordered = OrderingService.orderedItems(in: stored)
        XCTAssertEqual(ordered.compactMap { $0.note?.body }, ["A", "D", "F", "B", "E"])
        XCTAssertEqual(ordered.map(\.sortIndex), [0, 1, 2, 3, 4])

        XCTAssertThrowsError(try service.moveItems(in: collection, fromOffsets: IndexSet(integer: 5), toOffset: 0)) {
            XCTAssertEqual($0 as? CollectionService.ServiceError, .invalidMove)
        }
        XCTAssertEqual(OrderingService.orderedItems(in: collection).map(\.sortIndex), [0, 1, 2, 3, 4])
    }

    @MainActor
    func testRejectsDuplicateCaptureAndClipButAllowsDifferentCollections() async throws {
        let container = try makeModelContainer(inMemory: true)
        let context = ModelContext(container)
        let service = CollectionService(context: context)
        let first = try service.createCollection(name: "First")
        let second = try service.createCollection(name: "Second")
        let capture = Capture(imageFilename: "capture.png", thumbFilename: "thumb.jpg", pixelWidth: 100, pixelHeight: 100)
        let clip = Clip(capture: capture, rect: NormalizedRect(x: 0, y: 0, width: 1, height: 1))
        context.insert(clip)
        try context.save()

        let firstCapture = try service.addItem(.capture(capture), to: first, reason: "First reason")
        XCTAssertThrowsError(try service.addItem(.capture(capture), to: first)) {
            XCTAssertEqual($0 as? CollectionService.ServiceError, .duplicateItem)
        }
        try service.addItem(.clip(clip), to: first)
        XCTAssertThrowsError(try service.addItem(.clip(clip), to: first)) {
            XCTAssertEqual($0 as? CollectionService.ServiceError, .duplicateItem)
        }

        let secondCapture = try service.addItem(.capture(capture), to: second, reason: "Second reason")
        try service.addItem(.clip(clip), to: second)
        try service.renameCollection(second, to: "Renamed")
        try service.setReason("Updated", for: secondCapture)

        XCTAssertEqual(firstCapture.reason, "First reason")
        XCTAssertEqual(secondCapture.reason, "Updated")
        XCTAssertEqual(second.name, "Renamed")
        XCTAssertEqual(OrderingService.orderedItems(in: first).map(\.sortIndex), [0, 1])
        XCTAssertEqual(OrderingService.orderedItems(in: second).map(\.sortIndex), [0, 1])

        try service.deleteCollection(first)
        XCTAssertEqual(capture.items.compactMap { $0.collection?.id }, [second.id])
        XCTAssertEqual(clip.items.compactMap { $0.collection?.id }, [second.id])
    }
}
