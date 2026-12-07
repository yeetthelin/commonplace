import Foundation
import SwiftData
import XCTest
@testable import CommonplaceCore

final class CaptureServiceTests: XCTestCase {
    @MainActor
    func testDeleteRemovesCaptureMembershipsAndFilesButKeepsCollection() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let imageStore = ImageStore(directory: directory)
        let context = ModelContext(try makeModelContainer(inMemory: true))
        let collection = try CollectionService(context: context).createCollection(name: "Receipts")
        let capture = try ImportService(context: context, imageStore: imageStore, ocrMode: .deferred)
            .importImage(data: TestImages.encode(TestImages.receipt()), collection: collection)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: directory.path).count, 2)

        try CaptureService(context: context, imageStore: imageStore).deleteCapture(capture)

        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Capture>()), 0)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<CollectionItem>()), 0)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Collection>()), 1)
        XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath: directory.path).isEmpty)
    }

    @MainActor
    func testDeletingCaptureFromAnotherContextIsRejected() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let imageStore = ImageStore(directory: directory)
        let container = try makeModelContainer(inMemory: true)
        let capture = try ImportService(context: ModelContext(container), imageStore: imageStore, ocrMode: .deferred)
            .importImage(data: TestImages.encode(TestImages.receipt()))

        let service = CaptureService(context: ModelContext(container), imageStore: imageStore)
        XCTAssertThrowsError(try service.deleteCapture(capture)) {
            XCTAssertEqual($0 as? CaptureService.ServiceError, .unavailableCapture)
        }
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: directory.path).count, 2)
    }

    @MainActor
    func testSetTitleTrimsAndClearsAndMarkOpenedRecordsDate() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let imageStore = ImageStore(directory: directory)
        let context = ModelContext(try makeModelContainer(inMemory: true))
        let capture = try ImportService(context: context, imageStore: imageStore, ocrMode: .deferred)
            .importImage(data: TestImages.encode(TestImages.receipt()))
        let service = CaptureService(context: context, imageStore: imageStore)

        try service.setTitle("  Chair listing ", for: capture)
        XCTAssertEqual(capture.title, "Chair listing")
        try service.setTitle("   ", for: capture)
        XCTAssertNil(capture.title)

        XCTAssertNil(capture.lastOpenedAt)
        let opened = Date(timeIntervalSince1970: 1_800_000_000)
        try service.markOpened(capture, at: opened)
        XCTAssertEqual(capture.lastOpenedAt, opened)
    }
}
