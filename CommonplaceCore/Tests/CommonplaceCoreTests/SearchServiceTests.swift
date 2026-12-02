import Foundation
import SwiftData
import XCTest
@testable import CommonplaceCore

final class SearchServiceTests: XCTestCase {
    @MainActor
    func testMatchesCaseAndDiacriticsAcrossEveryResultGroup() async throws {
        let context = ModelContext(try makeModelContainer(inMemory: true))
        let capture = Capture(
            imageFilename: "capture.png", thumbFilename: "thumb.jpg", pixelWidth: 100, pixelHeight: 100,
            sourceApp: "Photothèque", sourceURL: URL(string: "https://example.com/receipt")
        )
        capture.title = "Menu"
        capture.ocrText = "Ordered at the CAFÉ"
        let clip = Clip(capture: capture, rect: NormalizedRect(x: 0, y: 0, width: 0.5, height: 0.5))
        clip.title = "Pastry"
        clip.ocrText = "Café au lait"
        let note = Note(body: "Meet at the cafe next week", parent: .capture(capture))
        let collection = Collection(name: "Outdoors and Cafés")
        context.insert(clip)
        context.insert(note)
        context.insert(collection)
        context.insert(Collection(name: "Other"))
        try context.save()

        let service = SearchService(context: context)
        let result = try service.search("  cAfE  ")
        XCTAssertEqual(result.captures.map(\.id), [capture.id])
        XCTAssertEqual(result.clips.map(\.id), [clip.id])
        XCTAssertEqual(result.notes.map(\.id), [note.id])
        XCTAssertEqual(result.collections.map(\.id), [collection.id])

        XCTAssertEqual(try service.search("menu").captures.map(\.id), [capture.id])
        XCTAssertEqual(try service.search("phototheque").captures.map(\.id), [capture.id])
        XCTAssertEqual(try service.search("example.com/rec").captures.map(\.id), [capture.id])
        XCTAssertEqual(try service.search("pastry").clips.map(\.id), [clip.id])

        for query in [" \n ", "nonexistent"] {
            let empty = try service.search(query)
            XCTAssertTrue(empty.captures.isEmpty && empty.clips.isEmpty && empty.notes.isEmpty && empty.collections.isEmpty)
        }
    }
}
