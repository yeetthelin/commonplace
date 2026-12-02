import Foundation
import SwiftData

@Model
public final class Clip {
    public var id: UUID
    public var createdAt: Date

    // Required at creation. SwiftData clears the backlink during the parent's cascade.
    @Relationship(deleteRule: .nullify)
    public private(set) var capture: Capture?

    public private(set) var rectX: Double
    public private(set) var rectY: Double
    public private(set) var rectW: Double
    public private(set) var rectH: Double
    public var ocrText: String = ""
    public var title: String?

    @Relationship(deleteRule: .cascade, inverse: \Note.clip)
    public private(set) var notes: [Note] = []

    @Relationship(deleteRule: .cascade, inverse: \CollectionItem.clip)
    public private(set) var items: [CollectionItem] = []

    public var rect: NormalizedRect {
        NormalizedRect(x: rectX, y: rectY, width: rectW, height: rectH)
    }

    public init(capture: Capture, rect: NormalizedRect) {
        self.id = UUID()
        self.createdAt = .now
        self.capture = capture
        self.rectX = rect.x
        self.rectY = rect.y
        self.rectW = rect.width
        self.rectH = rect.height
    }
}
