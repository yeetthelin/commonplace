import Foundation
import SwiftData
import XCTest
@testable import CommonplaceCore

final class SearchServiceTests: XCTestCase {
    @MainActor
    func testOCRSaveMakesScreenshotAndClipTextSearchable() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let context = ModelContext(try makeModelContainer(inMemory: true))
        let store = ImageStore(directory: directory)
        let importer = ImportService(context: context, imageStore: store, ocrMode: .deferred)
        let capture = try importer.importImage(data: TestImages.encode(TestImages.receipt()))
        let service = SearchService(context: context)
        XCTAssertTrue(try service.search("receipt").isEmpty)

        let ocrSave = expectation(description: "Background OCR saves the app model context")
        let observer = NotificationCenter.default.addObserver(
            forName: ModelContext.didSave, object: context, queue: nil
        ) { _ in ocrSave.fulfill() }
        do {
            defer { NotificationCenter.default.removeObserver(observer) }
            try await ImportService(context: context, imageStore: store).processPendingOCR()
            await fulfillment(of: [ocrSave], timeout: 2)
        }

        let clips = ClipService(context: context, imageStore: store)
        let clip = try await clips.createClip(
            from: capture, rect: NormalizedRect(x: 0, y: 0, width: 1, height: 0.5)
        )

        let found = try service.search("receipt")
        XCTAssertEqual(found.captures.map(\.id), [capture.id])
        XCTAssertEqual(found.clips.map(\.id), [clip.id])
        XCTAssertTrue(try service.search("second line").clips.isEmpty)
    }

    @MainActor
    func testCollectionSearchIncludesOnlyFiledItemsAndTheirNotes() throws {
        let context = ModelContext(try makeModelContainer(inMemory: true))
        let collections = CollectionService(context: context)
        let notes = NoteService(context: context)
        let gifts = try collections.createCollection(name: "Café gifts")
        let archive = try collections.createCollection(name: "Archive")
        let source = Capture(imageFilename: "source.png", thumbFilename: "source.jpg", pixelWidth: 100, pixelHeight: 100)
        source.ocrText = "CAFÉ original screenshot"
        let other = Capture(imageFilename: "other.png", thumbFilename: "other.jpg", pixelWidth: 100, pixelHeight: 100)
        other.ocrText = "CAFÉ receipt"
        let region = NormalizedRect(x: 0, y: 0, width: 0.5, height: 0.5)
        let clip = Clip(capture: source, rect: region)
        clip.ocrText = "Café gift"
        let sibling = Clip(capture: source, rect: region)
        sibling.ocrText = "Café unrelated detail"
        context.insert(source)
        context.insert(other)
        context.insert(clip)
        context.insert(sibling)
        try context.save()

        let membership = try collections.addItem(.clip(clip), to: gifts)
        try collections.addItem(.clip(clip), to: archive)
        try collections.addItem(.capture(source), to: archive)
        try collections.addItem(.capture(other), to: gifts)
        let clipNote = try notes.addNote(body: "Cafe clip annotation", to: .clip(clip))
        let captureNote = try notes.addNote(body: "Cafe receipt annotation", to: .capture(other))
        let collectionNote = try notes.addNote(body: "Cafe collection annotation", to: .collection(gifts))
        let standalone = try collections.addStandaloneNote(body: "Cafe standalone note", to: gifts)
        try notes.addNote(body: "Cafe unrelated source annotation", to: .capture(source))
        try notes.addNote(body: "Cafe unrelated clip annotation", to: .clip(sibling))

        let service = SearchService(context: context)
        let scoped = try service.search("  cafe  ", in: gifts)
        XCTAssertEqual(scoped.captures.map(\.id), [other.id])
        XCTAssertEqual(scoped.clips.map(\.id), [clip.id])
        XCTAssertEqual(Set(scoped.notes.map(\.id)), Set([clipNote.id, captureNote.id, collectionNote.id, standalone.id]))
        XCTAssertTrue(scoped.collections.isEmpty)
        XCTAssertTrue(try service.search(" ", in: gifts).isEmpty)
        XCTAssertTrue(try service.search("original screenshot", in: gifts).isEmpty)

        try collections.removeItem(membership)
        XCTAssertTrue(try service.search("cafe", in: gifts).clips.isEmpty)
        XCTAssertEqual(try service.search("cafe", in: archive).clips.map(\.id), [clip.id])
        XCTAssertEqual(Set(try service.search("cafe").clips.map(\.id)), Set([clip.id, sibling.id]))
    }

    @MainActor
    func testSnippetCentersOriginalMatchAndCollapsesOCRLineBreaks() async throws {
        let ocr = String(repeating: "Unrelated line. ", count: 12)
            + "Subtotal\nCAFÉ\n$5.25 " + String(repeating: "unrelated trailing text ", count: 10)
        let snippet = try XCTUnwrap(SearchService.snippet(in: ocr, matching: " cafe "))
        XCTAssertEqual(snippet.match, "CAFÉ")
        XCTAssertTrue(snippet.beforeMatch.hasPrefix("…"))
        XCTAssertTrue(snippet.beforeMatch.hasSuffix("Subtotal "))
        XCTAssertTrue(snippet.afterMatch.hasPrefix(" $5.25 "))
        XCTAssertTrue(snippet.afterMatch.hasSuffix("…"))
        XCTAssertNil(SearchService.snippet(in: ocr, matching: " "))
    }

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

        XCTAssertEqual(SearchService.snippet(for: capture, matching: "phototheque")?.match, "Photothèque")
        XCTAssertEqual(SearchService.snippet(for: clip, matching: "cafe")?.match, "Café")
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
