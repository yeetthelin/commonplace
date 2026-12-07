import CommonplaceCore
import SwiftUI

/// Collections a capture or clip belongs to, as chips. Tap a chip to open it; × removes the membership.
struct CollectionChipsSection: View {
    let items: [CollectionItem]
    let target: CollectionItem.Target
    let emptyFooter: String
    let onOpen: (CommonplaceCore.Collection) -> Void
    let onError: (String) -> Void
    @Environment(AppServices.self) private var services
    @State private var picking = false
    @State private var removing: CollectionItem?

    private var memberships: [CollectionItem] {
        items
            .filter { $0.collection != nil }
            .sorted { ($0.collection?.name ?? "") < ($1.collection?.name ?? "") }
    }

    var body: some View {
        Section {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(memberships) { item in
                        if let collection = item.collection {
                            chip(for: item, in: collection)
                        }
                    }
                    Button { picking = true } label: {
                        Label("Add", systemImage: "plus")
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .overlay(Capsule().strokeBorder(.tint))
                    }
                    .accessibilityLabel("Add to collection")
                }
                .buttonStyle(.borderless)
                .padding(.vertical, 4)
            }
            // Single row owns the presentations (see NotesSection).
            .sheet(isPresented: $picking) {
                CollectionPickerSheet(
                    excluding: Set(memberships.compactMap { $0.collection?.id }),
                    onPick: { collection in
                        do { try services.collections.addItem(target, to: collection) }
                        catch { onError("It couldn't be added to the collection.") }
                    },
                    onCreateFailed: { onError("The collection couldn't be created.") }
                )
            }
            .confirmationDialog(
                "Remove from collection?",
                isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
                titleVisibility: .visible,
                presenting: removing
            ) { item in
                Button("Remove from \(item.collection?.name ?? "collection")", role: .destructive) {
                    do { try services.collections.removeItem(item) }
                    catch { onError("It couldn't be removed from the collection.") }
                }
            } message: { item in
                Text(item.reason.map { "Its reason (\"\($0)\") will be removed too." } ?? "Nothing else is deleted.")
            }
        } header: {
            Text("Collections")
        } footer: {
            if memberships.isEmpty {
                Text(emptyFooter)
            }
        }
    }

    private func chip(for item: CollectionItem, in collection: CommonplaceCore.Collection) -> some View {
        HStack(spacing: 6) {
            Button(collection.name) { onOpen(collection) }
                .foregroundStyle(.primary)
            Button { removing = item } label: {
                Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
            }
            .accessibilityLabel("Remove from \(collection.name)")
        }
        .padding(.leading, 12)
        .padding(.trailing, 8)
        .padding(.vertical, 6)
        .background(.fill.tertiary, in: Capsule())
    }
}
