import Foundation
import SwiftData
import XCTest
@testable import CommonplaceCore

final class ClipServiceTests: XCTestCase {
    func testVisionRecognizesLinesInGeneratedImage() async throws {
        let text = try await OCRService().recognizeText(in: TestImages.receipt())
        XCTAssertEqual(text.components(separatedBy: "\n"), ["COMMONPLACE RECEIPT", "SECOND LINE"])
    }

    @MainActor
    func testClipOCRSeesOnlyTheCroppedRegion() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let imageStore = ImageStore(directory: directory)
        let container = try makeModelContainer(inMemory: true)
        let context = ModelContext(container)
        let importer = ImportService(context: context, imageStore: imageStore, ocrMode: .deferred)
        let capture = try importer.importImage(data: TestImages.encode(TestImages.receipt()))
        let service = ClipService(context: context, imageStore: imageStore)

        let rect = NormalizedRect(x: -0.25, y: 0, width: 1.25, height: 0.5)
        let clip = try await service.createClip(from: capture, rect: rect)
        XCTAssertEqual(clip.ocrText, "COMMONPLACE RECEIPT")
        XCTAssertEqual(capture.clips.map(\.id), [clip.id])
        XCTAssertEqual(clip.capture?.id, capture.id)

        let cropped = try ClipService.cropImage(filename: capture.imageFilename, rect: clip.rect, using: imageStore)
        XCTAssertEqual(cropped.width, 800)
        XCTAssertEqual(cropped.height, 160)
        let thumbnail = try service.thumbnail(for: clip, maxPixelSize: 200)
        XCTAssertEqual(thumbnail.width, 200)
        XCTAssertEqual(thumbnail.height, 40)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: directory.path).count, 2)

        do {
            _ = try await service.createClip(from: capture, rect: NormalizedRect(x: 0, y: 0, width: 0.019, height: 1))
            XCTFail("A clipped region below the minimum width should be rejected")
        } catch {
            XCTAssertEqual(error as? ClipService.ServiceError, .regionTooSmall)
        }
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Clip>()), 1)
    }

    @MainActor
    func testMultipleClipsTitleAndDeleteLeaveCaptureIntact() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let imageStore = ImageStore(directory: directory)
        let context = ModelContext(try makeModelContainer(inMemory: true))
        let capture = try ImportService(context: context, imageStore: imageStore, ocrMode: .deferred)
            .importImage(data: TestImages.encode(TestImages.receipt()))
        let collection = try CollectionService(context: context).createCollection(name: "Details")
        let service = ClipService(context: context, imageStore: imageStore, ocrService: StubRecognizer())

        let top = try await service.createClip(from: capture, rect: NormalizedRect(x: 0, y: 0, width: 1, height: 0.5))
        let bottom = try await service.createClip(from: capture, rect: NormalizedRect(x: 0, y: 0.5, width: 1, height: 0.5))
        XCTAssertEqual(Set(capture.clips.map(\.id)), [top.id, bottom.id])

        try service.setTitle("  Header ", for: top)
        XCTAssertEqual(top.title, "Header")
        try service.setTitle(" ", for: top)
        XCTAssertNil(top.title)

        try NoteService(context: context).addNote(body: "Why", to: .clip(top))
        try CollectionService(context: context).addItem(.clip(top), to: collection)
        try service.deleteClip(top)

        XCTAssertEqual(capture.clips.map(\.id), [bottom.id])
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Note>()), 0)
        XCTAssertTrue(collection.items.isEmpty)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Capture>()), 1)
    }
}

private struct StubRecognizer: TextRecognizing {
    func recognizeText(in image: CGImage) async throws -> String { "stub" }
}
