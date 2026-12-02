import Foundation
import SwiftData

@Model
public final class Collection {
    public var id: UUID
    public var createdAt: Date
    public var name: String

    @Relationship(deleteRule: .cascade, inverse: \CollectionItem.collection)
    public private(set) var items: [CollectionItem] = []

    @Relationship(deleteRule: .nullify, inverse: \Note.collection)
    public private(set) var notes: [Note] = []

    public init(name: String) {
        self.id = UUID()
        self.createdAt = .now
        self.name = name
    }
}
