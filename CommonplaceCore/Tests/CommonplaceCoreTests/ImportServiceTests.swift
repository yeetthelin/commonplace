import CoreGraphics
import Foundation
import ImageIO
import SwiftData
import XCTest
@testable import CommonplaceCore

final class ImportServiceTests: XCTestCase {
    @MainActor
    func testImportSavesCaptureAndMembershipBeforeOCRCompletes() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let imageStore = ImageStore(directory: directory)
        let container = try makeModelContainer(inMemory: true)
        let context = ModelContext(container)
        let recognizer = GatedRecognizer()
        let service = ImportService(context: context, imageStore: imageStore, ocrService: recognizer)
        let collection = try CollectionService(context: context).createCollection(name: "Receipts")
        let sourceURL = try XCTUnwrap(URL(string: "https://example.com/receipt"))
        let capturedAt = Date(timeIntervalSince1970: 1_700_000_000)

        let capture = try service.importImage(
            data: TestImages.encode(TestImages.receipt()), sourceApp: "Photos",
            sourceURL: sourceURL, collection: collection, capturedAt: capturedAt
        )
        await recognizer.waitUntilStarted()

        let readContext = ModelContext(container)
        let stored = try XCTUnwrap(readContext.fetch(FetchDescriptor<Capture>()).first)
        XCTAssertEqual(stored.id, capture.id)
        XCTAssertEqual(stored.ocrStatus, .pending)
        XCTAssertEqual(stored.ocrText, "")
        XCTAssertEqual(stored.items.first?.collection?.id, collection.id)
        XCTAssertEqual(stored.capturedAt, capturedAt)
        XCTAssertEqual(stored.sourceURL, sourceURL)
        XCTAssertEqual(stored.sourceApp, "Photos")
        XCTAssertEqual(stored.pixelWidth, 800)
        XCTAssertEqual(stored.pixelHeight, 320)
        XCTAssertEqual(try imageStore.loadImage(filename: stored.imageFilename).width, 800)

        await recognizer.finish()
        try await service.processPendingOCR()

        XCTAssertEqual(capture.ocrStatus, .done)
        XCTAssertEqual(capture.ocrText, "Recognized receipt")
        let calls = await recognizer.calls
        XCTAssertEqual(calls, 1)
    }

    @MainActor
    func testDeferredImportsAreReconciledAndFailuresAreRetriedOnce() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let imageStore = ImageStore(directory: directory)
        let container = try makeModelContainer(inMemory: true)
        let shareContext = ModelContext(container)
        let recognizer = FailingRecognizer()
        let appContext = ModelContext(container)
        let service = ImportService(context: appContext, imageStore: imageStore, ocrService: recognizer)
        try await service.processPendingOCR()

        let extensionService = ImportService(
            context: shareContext, imageStore: imageStore, ocrService: recognizer, ocrMode: .deferred
        )
        let data = try TestImages.encode(TestImages.receipt(), as: .jpeg, properties: [
            kCGImagePropertyExifDictionary: [
                kCGImagePropertyExifDateTimeOriginal: "2024:03:10 13:45:12",
                kCGImagePropertyExifOffsetTimeOriginal: "-04:00"
            ]
        ] as CFDictionary)
        let capture = try extensionService.importImage(data: data)
        try await extensionService.processPendingOCR()
        let initialCalls = await recognizer.calls
        XCTAssertEqual(initialCalls, 0)
        let expectedDate = ISO8601DateFormatter().date(from: "2024-03-10T17:45:12Z")
        XCTAssertNotNil(capture.capturedAt)
        XCTAssertEqual(capture.capturedAt, expectedDate)

        try await service.processPendingOCR()
        let stored = try XCTUnwrap(appContext.fetch(FetchDescriptor<Capture>()).first)
        XCTAssertEqual(stored.ocrStatus, .failed)
        XCTAssertFalse(stored.ocrRetryAttempted)

        try await service.processPendingOCR()
        XCTAssertEqual(stored.ocrStatus, .failed)
        XCTAssertTrue(stored.ocrRetryAttempted)

        let relaunchedService = ImportService(
            context: ModelContext(container), imageStore: imageStore, ocrService: recognizer
        )
        try await relaunchedService.processPendingOCR()
        let calls = await recognizer.calls
        XCTAssertEqual(calls, 2)
    }

    @MainActor
    func testRejectedCollectionLeavesNeitherCaptureNorFiles() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let container = try makeModelContainer(inMemory: true)
        let context = ModelContext(container)
        let otherContext = ModelContext(container)
        let collection = try CollectionService(context: otherContext).createCollection(name: "Other context")
        let service = ImportService(context: context, imageStore: ImageStore(directory: directory))
        let data = try TestImages.encode(TestImages.receipt())

        XCTAssertThrowsError(try service.importImage(data: data, collection: collection)) {
            XCTAssertEqual($0 as? CollectionService.ServiceError, .unavailableModel)
        }
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Capture>()), 0)
        XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath: directory.path).isEmpty)
    }
}

private actor GatedRecognizer: TextRecognizing {
    private(set) var calls = 0
    private var onStart: CheckedContinuation<Void, Never>?
    private var onFinish: CheckedContinuation<Void, Never>?

    func recognizeText(in image: CGImage) async throws -> String {
        calls += 1
        await withCheckedContinuation { continuation in
            onFinish = continuation
            onStart?.resume()
            onStart = nil
        }
        return "Recognized receipt"
    }

    func waitUntilStarted() async {
        guard calls == 0 else { return }
        await withCheckedContinuation { onStart = $0 }
    }

    func finish() {
        onFinish?.resume()
        onFinish = nil
    }
}

private actor FailingRecognizer: TextRecognizing {
    enum Unavailable: Error { case recognitionFailed }
    private(set) var calls = 0

    func recognizeText(in image: CGImage) async throws -> String {
        calls += 1
        throw Unavailable.recognitionFailed
    }
}
