import Foundation
import SwiftData

public struct SearchResults {
    public let captures: [Capture]
    public let clips: [Clip]
    public let notes: [Note]
    public let collections: [Collection]
}

@MainActor
public struct SearchService {
    private let context: ModelContext

    public init(context: ModelContext) {
        self.context = context
    }

    public func search(_ query: String) throws -> SearchResults {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else {
            return SearchResults(captures: [], clips: [], notes: [], collections: [])
        }

        func matches(_ fields: String?...) -> Bool {
            fields.contains { $0?.range(of: query, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
        }

        return try SearchResults(
            captures: context.fetch(FetchDescriptor<Capture>(sortBy: [SortDescriptor(\.importedAt, order: .reverse)]))
                .filter { matches($0.ocrText, $0.title, $0.sourceApp, $0.sourceURL?.absoluteString) },
            clips: context.fetch(FetchDescriptor<Clip>(sortBy: [SortDescriptor(\.createdAt, order: .reverse)]))
                .filter { matches($0.ocrText, $0.title) },
            notes: context.fetch(FetchDescriptor<Note>(sortBy: [SortDescriptor(\.createdAt, order: .reverse)]))
                .filter { matches($0.body) },
            collections: context.fetch(FetchDescriptor<Collection>(sortBy: [SortDescriptor(\.createdAt, order: .reverse)]))
                .filter { matches($0.name) }
        )
    }
}
