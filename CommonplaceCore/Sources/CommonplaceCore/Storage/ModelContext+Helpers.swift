import Foundation
import SwiftData

extension ModelContext {
    /// Saves, or discards the pending changes and rethrows so the context never keeps a failed edit.
    func saveOrRollback() throws {
        do {
            try save()
        } catch {
            rollback()
            throw error
        }
    }

    func capture(withID id: UUID) throws -> Capture? {
        var descriptor = FetchDescriptor<Capture>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        return try fetch(descriptor).first
    }
}
