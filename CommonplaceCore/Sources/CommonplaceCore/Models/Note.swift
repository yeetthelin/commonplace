import Foundation
import SwiftData

@Model
public final class Note {
    public enum Parent {
        case capture(Capture)
        case clip(Clip)
        case collection(Collection)
    }

    public var id: UUID
    public var createdAt: Date
    public var body: String

    @Relationship(deleteRule: .nullify)
    public private(set) var capture: Capture?

    @Relationship(deleteRule: .nullify)
    public private(set) var clip: Clip?

    @Relationship(deleteRule: .nullify)
    public private(set) var collection: Collection?

    @Relationship(deleteRule: .cascade, inverse: \CollectionItem.note)
    public private(set) var items: [CollectionItem] = []

    public init(body: String, parent: Parent? = nil) {
        self.id = UUID()
        self.createdAt = .now
        self.body = body
        switch parent {
        case .capture(let capture): self.capture = capture
        case .clip(let clip): self.clip = clip
        case .collection(let collection): self.collection = collection
        case nil: break
        }
    }
}
