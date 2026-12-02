import Foundation
import SwiftData

public enum OCRStatus: String, Codable {
    case pending, done, failed
}

@Model
public final class Capture {
    public var id: UUID
    public var createdAt: Date
    public var imageFilename: String
    public var thumbFilename: String
    public var title: String?
    public var capturedAt: Date?
    public var importedAt: Date
    public var lastOpenedAt: Date?
    public var pixelWidth: Int
    public var pixelHeight: Int
    public var ocrText: String = ""
    public var ocrStatus: OCRStatus = OCRStatus.pending
    var ocrRetryAttempted: Bool = false
    public var sourceApp: String?
    public var sourceURL: URL?
    public var wantsClipOnOpen: Bool = false

    @Relationship(deleteRule: .cascade, inverse: \Clip.capture)
    public private(set) var clips: [Clip] = []

    @Relationship(deleteRule: .cascade, inverse: \Note.capture)
    public private(set) var notes: [Note] = []

    @Relationship(deleteRule: .cascade, inverse: \CollectionItem.capture)
    public private(set) var items: [CollectionItem] = []

    public init(
        imageFilename: String,
        thumbFilename: String,
        pixelWidth: Int,
        pixelHeight: Int,
        capturedAt: Date? = nil,
        importedAt: Date = .now,
        sourceApp: String? = nil,
        sourceURL: URL? = nil
    ) {
        self.id = UUID()
        self.createdAt = importedAt
        self.imageFilename = imageFilename
        self.thumbFilename = thumbFilename
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
        self.capturedAt = capturedAt
        self.importedAt = importedAt
        self.sourceApp = sourceApp
        self.sourceURL = sourceURL
    }
}
