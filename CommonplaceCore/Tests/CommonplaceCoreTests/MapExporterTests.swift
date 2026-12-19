import CoreGraphics
import Foundation
import ImageIO
import SwiftData
import XCTest
@testable import CommonplaceCore

final class MapExporterTests: XCTestCase {
    func testHTMLRoundTripsDocumentAndKeepsScriptTagsClosed() throws {
        let document = MapDocument(
            version: 1,
            collection: .init(id: UUID(), name: "A & <B>", exportedAt: Date(timeIntervalSince1970: 1_800_000_000)),
            photos: [], clips: [],
            notes: [.init(id: UUID(), body: "</script><b>bold</b>", parent: .init(kind: .standalone, id: nil))],
            positions: [:]
        )
        let html = try MapHTML.render(document: document, images: [:])

        XCTAssertFalse(html.contains("</script><b>"))
        XCTAssertTrue(html.contains("<title>A &amp; &lt;B&gt; · Commonplace map</title>"))
        XCTAssertFalse(html.contains("{{DATA}}"))
        XCTAssertEqual(try embeddedDocument(in: html), document)
    }

    @MainActor
    func testDocumentIncludesEveryClipOfMemberPhotosAndNoteParents() async throws {
        let fixture = try await Fixture.make()
        defer { try? FileManager.default.removeItem(at: fixture.directory) }
        let document = MapExporter(imageStore: fixture.imageStore).document(for: fixture.collection)

        XCTAssertEqual(document.version, MapDocument.currentVersion)
        XCTAssertEqual(document.collection.name, "Chair project")

        let member = try XCTUnwrap(document.photos.first { $0.id == fixture.memberPhoto.id })
        XCTAssertTrue(member.isMember)
        XCTAssertEqual(member.reason, "the one we liked")
        let source = try XCTUnwrap(document.photos.first { $0.id == fixture.sourcePhoto.id })
        XCTAssertFalse(source.isMember, "a filed clip brings its source photo along")
        XCTAssertNil(source.reason)
        XCTAssertEqual(document.photos.count, 2)

        XCTAssertEqual(Set(document.clips.map(\.id)), [fixture.filedClip.id, fixture.unfiledClip.id, fixture.remoteClip.id])
        let filed = try XCTUnwrap(document.clips.first { $0.id == fixture.filedClip.id })
        XCTAssertTrue(filed.isMember)
        XCTAssertEqual(filed.reason, "price tag")
        XCTAssertEqual(filed.captureID, fixture.memberPhoto.id)
        XCTAssertEqual(filed.rect, MapDocument.Rect(x: 0.1, y: 0.2, w: 0.5, h: 0.3))
        XCTAssertFalse(try XCTUnwrap(document.clips.first { $0.id == fixture.unfiledClip.id }).isMember)
        XCTAssertTrue(try XCTUnwrap(document.clips.first { $0.id == fixture.remoteClip.id }).isMember)

        let parents = Dictionary(uniqueKeysWithValues: document.notes.map { ($0.body, $0.parent) })
        XCTAssertEqual(parents["on photo"], .init(kind: .capture, id: fixture.memberPhoto.id))
        XCTAssertEqual(parents["on clip"], .init(kind: .clip, id: fixture.filedClip.id))
        XCTAssertEqual(parents["about collection"], .init(kind: .collection, id: nil))
        XCTAssertEqual(parents["standalone"], .init(kind: .standalone, id: nil))
        XCTAssertEqual(document.notes.count, 4)
        XCTAssertTrue(document.positions.isEmpty)
    }

    @MainActor
    func testExportEmbedsOneJPEGPerPhotoAndClip() async throws {
        let fixture = try await Fixture.make()
        defer { try? FileManager.default.removeItem(at: fixture.directory) }
        let exporter = MapExporter(imageStore: fixture.imageStore)
        let html = String(decoding: try await exporter.export(fixture.collection), as: UTF8.self)

        let document = try embeddedDocument(in: html)
        let images = try embeddedImages(in: html)
        let keys = Set(document.photos.compactMap(\.imageKey) + document.clips.compactMap(\.imageKey))
        XCTAssertEqual(Set(images.keys), keys)
        XCTAssertEqual(images.count, 5)
        for (key, base64) in images {
            let data = try XCTUnwrap(Data(base64Encoded: base64), key)
            let source = try XCTUnwrap(CGImageSourceCreateWithData(data as CFData, nil))
            XCTAssertEqual(CGImageSourceGetType(source) as String?, "public.jpeg")
            let image = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil))
            let limit = key.hasPrefix("c-") ? MapExporter.clipPixelSize : MapExporter.photoPixelSize
            XCTAssertLessThanOrEqual(max(image.width, image.height), limit)
        }
    }

    @MainActor
    func testEmptyCollectionStillExports() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let context = ModelContext(try makeModelContainer(inMemory: true))
        let collection = try CollectionService(context: context).createCollection(name: "Empty")

        let html = String(
            decoding: try await MapExporter(imageStore: ImageStore(directory: directory)).export(collection),
            as: UTF8.self
        )
        let document = try embeddedDocument(in: html)
        XCTAssertTrue(document.photos.isEmpty && document.clips.isEmpty && document.notes.isEmpty)
        XCTAssertTrue(try embeddedImages(in: html).isEmpty)
    }

    func testFilenameRemovesPathSeparators() {
        XCTAssertEqual(MapExporter.filename(for: "Receipts 2026"), "Receipts 2026.commonplace.html")
        XCTAssertEqual(MapExporter.filename(for: "a/b:c"), "a-b-c.commonplace.html")
        XCTAssertEqual(MapExporter.filename(for: "   "), "Collection.commonplace.html")
    }

    private func embeddedDocument(in html: String) throws -> MapDocument {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(MapDocument.self, from: embeddedJSON(id: "cp-data", in: html))
    }

    private func embeddedImages(in html: String) throws -> [String: String] {
        try JSONDecoder().decode([String: String].self, from: embeddedJSON(id: "cp-images", in: html))
    }

    private func embeddedJSON(id: String, in html: String) throws -> Data {
        let start = try XCTUnwrap(html.range(of: #"<script type="application/json" id="\#(id)">"#))
        let end = try XCTUnwrap(html.range(of: "</script>", range: start.upperBound..<html.endIndex))
        return Data(html[start.upperBound..<end.lowerBound].utf8)
    }
}

/// A collection with a member photo (two clips, one filed), a filed clip from a non-member photo,
/// and one note of each kind.
@MainActor
private struct Fixture {
    let directory: URL
    let imageStore: ImageStore
    let context: ModelContext
    let collection: CommonplaceCore.Collection
    let memberPhoto: Capture
    let sourcePhoto: Capture
    let filedClip: Clip
    let unfiledClip: Clip
    let remoteClip: Clip

    static func make() async throws -> Fixture {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let imageStore = ImageStore(directory: directory)
        let context = ModelContext(try makeModelContainer(inMemory: true))
        let importer = ImportService(context: context, imageStore: imageStore, ocrMode: .deferred)
        let clips = ClipService(context: context, imageStore: imageStore, ocrService: NoTextRecognizer())
        let collections = CollectionService(context: context)
        let notes = NoteService(context: context)
        let imageData = try TestImages.encode(TestImages.receipt())

        let collection = try collections.createCollection(name: "Chair project")
        let memberPhoto = try importer.importImage(data: imageData)
        let sourcePhoto = try importer.importImage(data: imageData)
        try collections.addItem(.capture(memberPhoto), to: collection, reason: "the one we liked")
        let filedClip = try await clips.createClip(from: memberPhoto, rect: NormalizedRect(x: 0.1, y: 0.2, width: 0.5, height: 0.3))
        let unfiledClip = try await clips.createClip(from: memberPhoto, rect: NormalizedRect(x: 0.5, y: 0.5, width: 0.4, height: 0.4))
        let remoteClip = try await clips.createClip(from: sourcePhoto, rect: NormalizedRect(x: 0, y: 0, width: 0.5, height: 0.5))
        try collections.addItem(.clip(filedClip), to: collection, reason: "price tag")
        try collections.addItem(.clip(remoteClip), to: collection)

        try notes.addNote(body: "on photo", to: .capture(memberPhoto))
        try notes.addNote(body: "on clip", to: .clip(filedClip))
        try notes.addNote(body: "about collection", to: .collection(collection))
        try collections.addStandaloneNote(body: "standalone", to: collection)

        return Fixture(
            directory: directory, imageStore: imageStore, context: context, collection: collection,
            memberPhoto: memberPhoto, sourcePhoto: sourcePhoto,
            filedClip: filedClip, unfiledClip: unfiledClip, remoteClip: remoteClip
        )
    }
}

private struct NoTextRecognizer: TextRecognizing {
    func recognizeText(in image: CGImage) async throws -> String { "" }
}
