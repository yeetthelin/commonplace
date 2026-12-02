import Foundation
import SwiftData

@Model
public final class CollectionItem {
    public enum Kind: String, Codable {
        case capture, clip, note
    }

    public enum Target {
        case capture(Capture)
        case clip(Clip)
        case note(Note)
    }

    public enum ValidationError: Error, Equatable {
        case noteHasParent
    }

    public var id: UUID
    public var createdAt: Date

    // Required at creation. SwiftData clears the backlink during the parent's cascade.
    @Relationship(deleteRule: .nullify)
    public private(set) var collection: Collection?

    public private(set) var kind: Kind

    @Relationship(deleteRule: .nullify)
    public private(set) var capture: Capture?

    @Relationship(deleteRule: .nullify)
    public private(set) var clip: Clip?

    @Relationship(deleteRule: .nullify)
    public private(set) var note: Note?

    public var sortIndex: Int
    public var reason: String?

    public init(collection: Collection, target: Target, sortIndex: Int, reason: String? = nil) throws {
        if case .note(let note) = target,
           note.capture != nil || note.clip != nil || note.collection != nil {
            throw ValidationError.noteHasParent
        }

        self.id = UUID()
        self.createdAt = .now
        self.collection = collection
        self.sortIndex = sortIndex
        self.reason = reason

        switch target {
        case .capture(let capture):
            self.kind = .capture
            self.capture = capture
        case .clip(let clip):
            self.kind = .clip
            self.clip = clip
        case .note(let note):
            self.kind = .note
            self.note = note
        }
    }
}
