import CommonplaceCore
import SwiftData
import SwiftUI

/// Picks one collection to file a capture into, or creates a new one. Calls `onPick` and dismisses.
struct CollectionPickerSheet: View {
    /// Collections already containing the item; hidden from the list.
    var excluding: Set<UUID> = []
    let onPick: (CommonplaceCore.Collection) -> Void
    let onCreateFailed: () -> Void

    @Query(sort: \CommonplaceCore.Collection.name) private var collections: [CommonplaceCore.Collection]
    @Environment(AppServices.self) private var services
    @Environment(\.dismiss) private var dismiss
    @State private var newName = ""

    private var trimmedName: String { newName.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            List {
                ForEach(collections.filter { !excluding.contains($0.id) }) { collection in
                    Button(collection.name) { pick(collection) }
                }
                Section("New collection") {
                    TextField("Name", text: $newName)
                    Button("Create and add") {
                        do {
                            pick(try services.collections.createCollection(name: trimmedName))
                        } catch {
                            dismiss()
                            onCreateFailed()
                        }
                    }
                    .disabled(trimmedName.isEmpty)
                }
            }
            .libraryBackground()
            .navigationTitle("Add to collection")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Cancel") { dismiss() } }
        }
    }

    private func pick(_ collection: CommonplaceCore.Collection) {
        dismiss()
        onPick(collection)
    }
}
