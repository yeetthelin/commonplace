import Foundation
import SwiftData
import XCTest
@testable import CommonplaceCore

final class NoteServiceTests: XCTestCase {
    @MainActor
    func testAddEditDeleteCaptureNote() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let context = ModelContext(try makeModelContainer(inMemory: true))
        let capture = try ImportService(context: context, imageStore: ImageStore(directory: directory), ocrMode: .deferred)
            .importImage(data: TestImages.encode(TestImages.receipt()))
        let service = NoteService(context: context)

        let note = try service.addNote(body: "  Why I saved this \n", to: .capture(capture))
        XCTAssertEqual(capture.notes.map(\.body), ["Why I saved this"])
        XCTAssertTrue(note.capture === capture)

        try service.updateNote(note, body: "Edited")
        XCTAssertEqual(capture.notes.first?.body, "Edited")
        XCTAssertThrowsError(try service.updateNote(note, body: "   ")) {
            XCTAssertEqual($0 as? NoteService.ServiceError, .emptyBody)
        }
        XCTAssertEqual(note.body, "Edited")

        try service.deleteNote(note)
        XCTAssertTrue(capture.notes.isEmpty)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Note>()), 0)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Capture>()), 1)
    }

    @MainActor
    func testRejectsEmptyNewNote() throws {
        let context = ModelContext(try makeModelContainer(inMemory: true))
        let collection = try CollectionService(context: context).createCollection(name: "Refs")
        XCTAssertThrowsError(try NoteService(context: context).addNote(body: " ", to: .collection(collection))) {
            XCTAssertEqual($0 as? NoteService.ServiceError, .emptyBody)
        }
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Note>()), 0)
    }
}
