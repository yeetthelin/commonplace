import Foundation

@MainActor
public enum OrderingService {
    public static func orderedItems(in collection: Collection) -> [CollectionItem] {
        collection.items.filter { !$0.isDeleted }.sorted {
            if $0.sortIndex == $1.sortIndex {
                return $0.id.uuidString < $1.id.uuidString
            }
            return $0.sortIndex < $1.sortIndex
        }
    }

    /// Offsets refer to the original list, like SwiftUI's onMove.
    static func move(_ items: [CollectionItem], fromOffsets offsets: IndexSet, toOffset destination: Int) throws {
        guard (0...items.count).contains(destination),
              offsets.allSatisfy(items.indices.contains) else {
            throw CollectionService.ServiceError.invalidMove
        }
        guard !offsets.isEmpty else { return }

        let movedItems = offsets.map { items[$0] }
        let insertionIndex = destination - offsets.count(in: 0..<destination)
        var remaining = items.enumerated().filter { !offsets.contains($0.offset) }.map(\.element)
        remaining.insert(contentsOf: movedItems, at: insertionIndex)
        for (index, item) in remaining.enumerated() {
            item.sortIndex = index
        }
    }
}
