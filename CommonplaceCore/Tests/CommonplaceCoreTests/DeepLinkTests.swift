import Foundation
import SwiftData
import XCTest
@testable import CommonplaceCore

final class DeepLinkTests: XCTestCase {
    func testLiftLinkRoundTrips() throws {
        let id = UUID()
        let link = DeepLink(captureID: id, lift: true)
        XCTAssertEqual(link.url.absoluteString, "commonplace://capture/\(id.uuidString)?action=lift")
        XCTAssertEqual(DeepLink(url: link.url), link)
    }

    func testPlainCaptureLinkHasNoLift() throws {
        let id = UUID()
        let url = try XCTUnwrap(URL(string: "commonplace://capture/\(id.uuidString)"))
        XCTAssertEqual(DeepLink(url: url), DeepLink(captureID: id, lift: false))
    }

    func testRejectsOtherURLs() throws {
        let id = UUID().uuidString
        for string in [
            "https://capture/\(id)", "commonplace://clip/\(id)", "commonplace://capture/not-a-uuid",
            "commonplace://capture/\(id)/extra", "commonplace://capture"
        ] {
            XCTAssertNil(DeepLink(url: try XCTUnwrap(URL(string: string))), string)
        }
    }

    @MainActor
    func testClipRequestIsConsumedOnce() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let imageStore = ImageStore(directory: directory)
        let context = ModelContext(try makeModelContainer(inMemory: true))
        let capture = try ImportService(context: context, imageStore: imageStore, ocrMode: .deferred)
            .importImage(data: TestImages.encode(TestImages.receipt()))
        let service = CaptureService(context: context, imageStore: imageStore)

        XCTAssertFalse(try service.consumeClipRequest(capture))
        try service.requestClipOnOpen(capture)
        XCTAssertTrue(capture.wantsClipOnOpen)
        XCTAssertTrue(try service.consumeClipRequest(capture))
        XCTAssertFalse(try service.consumeClipRequest(capture))
        XCTAssertFalse(capture.wantsClipOnOpen)
    }
}
