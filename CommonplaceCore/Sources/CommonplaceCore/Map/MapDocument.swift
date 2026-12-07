import Foundation

/// Everything the desktop Collection Map needs except the image bytes (design.md §14).
/// Embedded as JSON in the exported HTML. The desktop page edits its own copy; nothing comes back.
public struct MapDocument: Codable, Equatable, Sendable {
    public static let currentVersion = 1

    public struct CollectionInfo: Codable, Equatable, Sendable {
        public var id: UUID
        public var name: String
        public var exportedAt: Date
    }

    public struct Photo: Codable, Equatable, Sendable {
        public var id: UUID
        public var title: String?
        /// The membership's "why it belongs here". Nil for source photos that aren't members.
        public var reason: String?
        /// False for a photo shown only because a filed clip was lifted from it.
        public var isMember: Bool
        public var width: Int
        public var height: Int
        public var imageKey: String?
    }

    public struct Rect: Codable, Equatable, Sendable {
        public var x: Double
        public var y: Double
        public var w: Double
        public var h: Double
    }

    public struct Clip: Codable, Equatable, Sendable {
        public var id: UUID
        public var captureID: UUID
        public var rect: Rect
        public var title: String?
        public var reason: String?
        /// False for clips shown only because their source photo is in the collection.
        public var isMember: Bool
        public var imageKey: String?
    }

    public struct Note: Codable, Equatable, Sendable {
        public enum ParentKind: String, Codable, Sendable {
            case capture, clip, collection, standalone
        }

        public struct Parent: Codable, Equatable, Sendable {
            public var kind: ParentKind
            /// Nil for collection and standalone notes.
            public var id: UUID?
        }

        public var id: UUID
        public var body: String
        public var parent: Parent
    }

    public struct Position: Codable, Equatable, Sendable {
        public var x: Double
        public var y: Double
    }

    public var version: Int
    public var collection: CollectionInfo
    public var photos: [Photo]
    public var clips: [Clip]
    public var notes: [Note]
    /// Card positions by node id, filled in by the desktop page. Empty on export (auto layout).
    public var positions: [String: Position]
}
