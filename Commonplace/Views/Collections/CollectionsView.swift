import SwiftUI
import SwiftData
import CommonplaceCore

struct CollectionsView: View {
    @Query(sort: \CommonplaceCore.Collection.name) private var collections: [CommonplaceCore.Collection]
    @Environment(AppServices.self) private var services
    @State private var editingName = false
    @State private var name = ""
    @State private var renaming: CommonplaceCore.Collection?
    @State private var deleting: CommonplaceCore.Collection?
    @State private var failed = false

    var body: some View {
        RoutedStack {
            List(collections) { collection in
                NavigationLink(value: Route.collection(collection)) {
                    HStack {
                        if let first = OrderingService.orderedItems(in: collection).first {
                            CollectionThumbnail(item: first)
                        }
                        VStack(alignment: .leading) {
                            Text(collection.name)
                            Text("\(collection.items.count) items").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                .contextMenu {
                    Button("Rename", systemImage: "pencil") {
                        renaming = collection
                        name = collection.name
                        editingName = true
                    }
                    Button("Delete", systemImage: "trash", role: .destructive) { deleting = collection }
                }
            }
            .overlay {
                if collections.isEmpty {
                    ContentUnavailableView("No Collections Yet", systemImage: "square.stack")
                }
            }
            .navigationTitle("Collections")
            .toolbar {
                Button("New collection", systemImage: "plus") {
                    renaming = nil
                    name = ""
                    editingName = true
                }
            }
            .alert(renaming == nil ? "New collection" : "Rename collection", isPresented: $editingName) {
                TextField("Name", text: $name)
                Button("Cancel", role: .cancel) {}
                Button("Save") {
                    let value = name.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !value.isEmpty else { return }
                    do {
                        if let renaming { try services.collections.renameCollection(renaming, to: value) }
                        else { try services.collections.createCollection(name: value) }
                    } catch { failed = true }
                }
            }
            .confirmationDialog("Delete collection?", isPresented: Binding(
                get: { deleting != nil }, set: { if !$0 { deleting = nil } }
            ), presenting: deleting) { collection in
                Button("Delete", role: .destructive) {
                    do { try services.collections.deleteCollection(collection) }
                    catch { failed = true }
                }
            } message: { _ in
                Text("Your screenshots and clips will be kept.")
            }
            .alert("Couldn't Save Changes", isPresented: $failed) { Button("OK", role: .cancel) {} }
        }
    }
}

/// Collection Detail (design.md §7.4). Also pushed from Capture Detail's collection chips.
struct CollectionContents: View {
    let collection: CommonplaceCore.Collection
    @Environment(AppServices.self) private var services
    @State private var adding = false
    @State private var writing = false
    @State private var reasonItem: CollectionItem?
    @State private var note: Note?
    @State private var draft = ""
    @State private var failed = false

    var body: some View {
        let items = OrderingService.orderedItems(in: collection)
        List {
            ForEach(collection.notes) { note in Text(note.body) }
            ForEach(items) { item in
                Group {
                    if let capture = item.capture {
                        NavigationLink(value: Route.capture(capture)) { row(for: item) }
                    } else if let clip = item.clip {
                        NavigationLink(value: Route.clip(clip)) { row(for: item) }
                    } else {
                        row(for: item)
                            .contentShape(Rectangle())
                            .onTapGesture {
                                if let existing = item.note {
                                    note = existing
                                    draft = existing.body
                                    writing = true
                                }
                            }
                    }
                }
                .contextMenu {
                    Button("Edit reason") {
                        draft = item.reason ?? ""
                        reasonItem = item
                    }
                }
            }
            .onMove { offsets, destination in
                perform { try services.collections.moveItems(in: collection, fromOffsets: offsets, toOffset: destination) }
            }
            .onDelete { offsets in
                for item in offsets.map({ items[$0] }) {
                    perform { try services.collections.removeItem(item) }
                }
            }
        }
        .navigationTitle(collection.name)
        .toolbar {
            EditButton()
            ExportMapButton(collection: collection)
            Menu("Add", systemImage: "plus") {
                Button("Add existing") { adding = true }
                Button("New note") {
                    note = nil
                    draft = ""
                    writing = true
                }
            }
        }
        .sheet(isPresented: $adding) { ExistingItemPicker(collection: collection) }
        .sheet(isPresented: $writing) {
            NavigationStack {
                TextEditor(text: $draft).padding()
                    .navigationTitle(note == nil ? "New note" : "Edit note")
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Cancel") { writing = false }
                        }
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Save") {
                                let body = draft.trimmingCharacters(in: .whitespacesAndNewlines)
                                writing = false
                                perform {
                                    if let note { try services.collections.updateNote(note, body: body) }
                                    else { try services.collections.addStandaloneNote(body: body, to: collection) }
                                }
                            }
                            .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }
                    }
            }
        }
        .alert("Edit reason", isPresented: Binding(
            get: { reasonItem != nil }, set: { if !$0 { reasonItem = nil } }
        ), presenting: reasonItem) { item in
            TextField("Why is this in the collection?", text: $draft)
            Button("Cancel", role: .cancel) {}
            Button("Save") {
                let value = draft.trimmingCharacters(in: .whitespacesAndNewlines)
                perform { try services.collections.setReason(value.isEmpty ? nil : value, for: item) }
            }
        }
        .alert("Couldn't Save Changes", isPresented: $failed) { Button("OK", role: .cancel) {} }
    }

    private func row(for item: CollectionItem) -> some View {
        HStack {
            CollectionThumbnail(item: item)
            VStack(alignment: .leading) {
                Text(item.note?.body ?? item.capture?.title ?? item.clip?.title ?? (item.kind == .clip ? "Clip" : "Screenshot"))
                if let reason = item.reason {
                    Text(reason).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }

    private func perform(_ action: () throws -> Void) {
        do { try action() }
        catch { failed = true }
    }
}

struct CollectionThumbnail: View {
    let item: CollectionItem

    var body: some View {
        Group {
            if let filename = item.capture?.thumbFilename {
                ThumbnailImage(filename: filename)
            } else if let clip = item.clip {
                ClipThumbnail(clip: clip)
            } else {
                Image(systemName: "note.text").foregroundStyle(.secondary)
            }
        }
        .frame(width: 48, height: 56)
        .clipped()
    }
}

private struct ExistingItemPicker: View {
    let collection: CommonplaceCore.Collection
    @Query(sort: \Capture.importedAt, order: .reverse) private var captures: [Capture]
    @Query private var clips: [Clip]
    @Environment(AppServices.self) private var services
    @Environment(\.dismiss) private var dismiss
    @State private var failed = false

    var body: some View {
        NavigationStack {
            List {
                Section("Screenshots") {
                    ForEach(captures.filter { capture in !collection.items.contains { $0.capture?.id == capture.id } }) { capture in
                        Button { add(.capture(capture)) } label: {
                            HStack {
                                ThumbnailImage(filename: capture.thumbFilename).frame(width: 48, height: 56).clipped()
                                Text(capture.title ?? "Screenshot")
                            }
                        }
                    }
                }
                Section("Clips") {
                    ForEach(clips.filter { clip in !collection.items.contains { $0.clip?.id == clip.id } }) { clip in
                        Button { add(.clip(clip)) } label: {
                            HStack {
                                ClipThumbnail(clip: clip).frame(width: 48, height: 56)
                                Text(clip.title ?? "Clip")
                            }
                        }
                    }
                }
            }
            .navigationTitle("Add existing")
            .toolbar { Button("Done") { dismiss() } }
            .alert("Couldn't Add Item", isPresented: $failed) { Button("OK", role: .cancel) {} }
        }
    }

    private func add(_ target: CollectionItem.Target) {
        do { try services.collections.addItem(target, to: collection) }
        catch { failed = true }
    }
}

#if DEBUG
#Preview {
    CollectionsView().previewEnvironment()
}
#endif
