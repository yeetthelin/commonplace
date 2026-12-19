import Foundation
import SwiftData

public struct SearchResults {
    public let captures: [Capture]
    public let clips: [Clip]
    public let notes: [Note]
    public let collections: [Collection]

    public var isEmpty: Bool {
        captures.isEmpty && clips.isEmpty && notes.isEmpty && collections.isEmpty
    }
}

public struct SearchSnippet {
    public let beforeMatch: String
    public let match: String
    public let afterMatch: String
}

@MainActor
public struct SearchService {
    private let context: ModelContext

    public init(context: ModelContext) {
        self.context = context
    }

    public func search(_ query: String, in collection: Collection? = nil) throws -> SearchResults {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else {
            return SearchResults(captures: [], clips: [], notes: [], collections: [])
        }

        if let collection {
            let captures = collection.items.compactMap(\.capture)
            let clips = collection.items.compactMap(\.clip)
            let notes = collection.notes + collection.items.compactMap(\.note)
                + captures.flatMap(\.notes) + clips.flatMap(\.notes)
            return SearchResults(
                captures: captures.sorted { $0.importedAt > $1.importedAt }
                    .filter { Self.firstMatch(in: Self.fields(of: $0), query: query) != nil },
                clips: clips.sorted { $0.createdAt > $1.createdAt }
                    .filter { Self.firstMatch(in: Self.fields(of: $0), query: query) != nil },
                notes: notes.sorted { $0.createdAt > $1.createdAt }
                    .filter { Self.firstMatch(in: [$0.body], query: query) != nil },
                collections: []
            )
        }

        return try SearchResults(
            captures: context.fetch(FetchDescriptor<Capture>(sortBy: [SortDescriptor(\.importedAt, order: .reverse)]))
                .filter { Self.firstMatch(in: Self.fields(of: $0), query: query) != nil },
            clips: context.fetch(FetchDescriptor<Clip>(sortBy: [SortDescriptor(\.createdAt, order: .reverse)]))
                .filter { Self.firstMatch(in: Self.fields(of: $0), query: query) != nil },
            notes: context.fetch(FetchDescriptor<Note>(sortBy: [SortDescriptor(\.createdAt, order: .reverse)]))
                .filter { Self.firstMatch(in: [$0.body], query: query) != nil },
            collections: context.fetch(FetchDescriptor<Collection>(sortBy: [SortDescriptor(\.createdAt, order: .reverse)]))
                .filter { Self.firstMatch(in: [$0.name], query: query) != nil }
        )
    }

    public static func snippet(for capture: Capture, matching query: String) -> SearchSnippet? {
        snippet(in: fields(of: capture), matching: query)
    }

    public static func snippet(for clip: Clip, matching query: String) -> SearchSnippet? {
        snippet(in: fields(of: clip), matching: query)
    }

    public static func snippet(in text: String, matching query: String) -> SearchSnippet? {
        snippet(in: [text], matching: query)
    }

    private static func fields(of capture: Capture) -> [String?] {
        [capture.title, capture.ocrText, capture.sourceApp, capture.sourceURL?.absoluteString]
    }

    private static func fields(of clip: Clip) -> [String?] {
        [clip.title, clip.ocrText]
    }

    private static func snippet(in fields: [String?], matching query: String) -> SearchSnippet? {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty, let (text, range) = firstMatch(in: fields, query: query) else { return nil }
        let start = text.index(range.lowerBound, offsetBy: -20, limitedBy: text.startIndex) ?? text.startIndex
        let end = text.index(range.upperBound, offsetBy: 48, limitedBy: text.endIndex) ?? text.endIndex

        func singleLine(_ slice: Substring) -> String {
            slice.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
        }

        return SearchSnippet(
            beforeMatch: (start == text.startIndex ? "" : "…") + singleLine(text[start..<range.lowerBound]),
            match: singleLine(text[range]),
            afterMatch: singleLine(text[range.upperBound..<end]) + (end == text.endIndex ? "" : "…")
        )
    }

    private static func firstMatch(in fields: [String?], query: String) -> (String, Range<String.Index>)? {
        for case let text? in fields {
            if let range = text.range(of: query, options: [.caseInsensitive, .diacriticInsensitive]) {
                return (text, range)
            }
        }
        return nil
    }
}
