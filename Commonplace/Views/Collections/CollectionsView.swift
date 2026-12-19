import SwiftUI
import SwiftData
import CommonplaceCore

struct CollectionsView: View {
    var onInbox: (() -> Void)? = nil
    var onSearch: (() -> Void)? = nil
    @Query(sort: \CommonplaceCore.Collection.name) private var collections: [CommonplaceCore.Collection]
    @Query(sort: \Capture.importedAt, order: .reverse) private var captures: [Capture]
    @Environment(AppServices.self) private var services
    @State private var editingName = false
    @State private var name = ""
    @State private var renaming: CommonplaceCore.Collection?
    @State private var deleting: CommonplaceCore.Collection?
    @State private var failed = false

    var body: some View {
        RoutedStack {
            ScrollView {
                let inbox = captures.filter { $0.items.isEmpty }
                if let onInbox, !inbox.isEmpty {
                    Button(action: onInbox) {
                        HStack(spacing: 12) {
                            ForEach(Array(inbox.prefix(3))) { capture in
                                ThumbnailImage(filename: capture.thumbFilename)
                                    .frame(width: 27, height: 36)
                                    .clipShape(RoundedRectangle(cornerRadius: 5))
                                    .accessibilityHidden(true)
                            }
                            VStack(alignment: .leading) {
                                Text("Unorganized").font(.headline)
                                Text("\(inbox.count) in Inbox").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right").foregroundStyle(.secondary)
                        }
                        .padding(12)
                        .background(LibraryPalette.surface, in: RoundedRectangle(cornerRadius: 16))
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, 16)
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 155), spacing: 16)], spacing: 20) {
                    ForEach(collections) { collection in
                        NavigationLink(value: Route.collection(collection)) {
                            collectionCover(collection)
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button("Rename", systemImage: "pencil") {
                                renaming = collection
                                name = collection.name
                                editingName = true
                            }
                            Button("Delete", systemImage: "trash", role: .destructive) { deleting = collection }
                        }
                    }
                }
                .padding(16)
            }
            .overlay {
                if collections.isEmpty && captures.allSatisfy({ !$0.items.isEmpty }) {
                    ContentUnavailableView("No Collections Yet", systemImage: "square.stack")
                        .allowsHitTesting(false)
                }
            }
            .navigationTitle("Commonplace")
            .toolbar {
                if let onSearch {
                    Button("Search", systemImage: "magnifyingglass", action: onSearch)
                }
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

    private func collectionCover(_ collection: CommonplaceCore.Collection) -> some View {
        let items = OrderingService.orderedItems(in: collection)
        let sourceIDs = Set(items.compactMap { $0.clip?.capture?.id })
        let standaloneCaptures = items.filter { item in
            item.capture.map { !sourceIDs.contains($0.id) } ?? false
        }
        // The last card is painted on top, so keep the first clip in the foreground.
        let coverItems = Array((items.filter { $0.clip != nil } + standaloneCaptures).prefix(3).reversed())
        return VStack(alignment: .leading, spacing: 6) {
            ZStack {
                if coverItems.isEmpty {
                    RoundedRectangle(cornerRadius: 16)
                        .strokeBorder(.black.opacity(0.12), style: StrokeStyle(dash: [4]))
                        .frame(width: 100, height: 108)
                        .overlay {
                            Image(systemName: "square.stack").font(.title2).foregroundStyle(.secondary)
                        }
                }
                ForEach(Array(coverItems.enumerated()), id: \.element.id) { index, item in
                    let position = index == coverItems.count - 1 ? 0.0 : (index == 0 ? -1.0 : 1.0)
                    Group {
                        if let capture = item.capture {
                            ThumbnailImage(filename: capture.thumbFilename)
                        } else if let clip = item.clip {
                            ClipThumbnail(clip: clip)
                        }
                    }
                    .frame(width: 90, height: 104)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .padding(3)
                    .background(.white, in: RoundedRectangle(cornerRadius: 15))
                    .overlay { RoundedRectangle(cornerRadius: 15).strokeBorder(.black.opacity(0.12)) }
                    .rotationEffect(.degrees(position * 12))
                    .offset(x: position * 23, y: position == 0 ? 6 : -4)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 138)
            .accessibilityHidden(true)
            Text(collection.name).font(.headline)
            Text("\(collection.items.count) items").font(.subheadline).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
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
    @State private var editMode: EditMode = .inactive
    @State private var showsOriginals = false
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let items = OrderingService.orderedItems(in: collection)
        withEditors(Group {
            if editMode.isEditing {
                editingList(items)
            } else {
                board(items)
            }
        }
        .environment(\.editMode, $editMode)
        .navigationTitle(collection.name)
        .toolbar {
            NavigationLink(value: Route.collectionSearch(collection)) {
                Label("Search collection", systemImage: "magnifyingglass")
            }
            Button(editMode.isEditing ? "Done" : "Edit") {
                editMode = editMode.isEditing ? .inactive : .active
            }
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
        )
    }

    private func board(_ items: [CollectionItem]) -> some View {
        let sourceIDs = Set(items.compactMap { $0.clip?.capture?.id })
        let originals = items.filter { item in
            item.capture.map { sourceIDs.contains($0.id) } ?? false
        }
        let originalIDs = Set(originals.map(\.id))
        let primaryItems = items.filter { !originalIDs.contains($0.id) }

        return ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                ForEach(collection.notes) { note in noteTile(note) }
                if items.isEmpty && collection.notes.isEmpty {
                    ContentUnavailableView("Empty for now", systemImage: "square.stack",
                                           description: Text("Add a screenshot, clip, or note."))
                }
                itemGrid(primaryItems)
                if !originals.isEmpty {
                    DisclosureGroup(isExpanded: $showsOriginals) {
                        itemGrid(originals)
                            .padding(.top, 12)
                    } label: {
                        Label("Original screenshots (\(originals.count))", systemImage: "photo.on.rectangle")
                            .font(.subheadline.weight(.medium))
                    }
                    .padding(.top, 8)
                }
            }
            .padding(16)
        }
    }

    private func itemGrid(_ items: [CollectionItem]) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: typeSize.isAccessibilitySize ? 260 : 150), spacing: 12)], alignment: .leading, spacing: 16) {
            ForEach(items) { item in
                Group {
                    if let capture = item.capture {
                        NavigationLink(value: Route.capture(capture)) {
                            mediaTile(title: capture.title ?? "Screenshot", source: nil, context: item.reason) {
                                ThumbnailImage(filename: capture.thumbFilename)
                            }
                        }
                    } else if let clip = item.clip {
                        NavigationLink(value: Route.clip(clip)) {
                            mediaTile(title: clip.title ?? "Clip", source: clip.capture?.title ?? "Screenshot",
                                      context: item.reason ?? clip.notes.sorted { $0.createdAt < $1.createdAt }.first?.body) {
                                ClipThumbnail(clip: clip)
                            }
                        }
                    } else if let note = item.note {
                        noteTile(note)
                    }
                }
                .buttonStyle(.plain)
                .contextMenu {
                    Button("Edit reason") { draft = item.reason ?? ""; reasonItem = item }
                }
            }
        }
    }

    private func mediaTile(title: String, source: String?, context: String?, @ViewBuilder image: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Color.clear.aspectRatio(4 / 5, contentMode: .fit)
                .overlay { image() }
                .background(LibraryPalette.surface)
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(.black.opacity(0.08)) }
                .accessibilityHidden(true)
            Text(title).font(.subheadline.weight(.medium)).lineLimit(2)
            if let context, !context.isEmpty {
                Text(context).font(.caption).foregroundStyle(.secondary).lineLimit(2)
            }
            if let source {
                Label("From \(source)", systemImage: "crop").font(.caption).foregroundStyle(.secondary).lineLimit(2)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func noteTile(_ existing: Note) -> some View {
        Button {
            note = existing
            draft = existing.body
            writing = true
        } label: {
            VStack(alignment: .leading, spacing: 9) {
                Label("Note", systemImage: "note.text").font(.caption.weight(.medium)).foregroundStyle(.secondary)
                Text(existing.body).font(.body).lineLimit(6)
                    .multilineTextAlignment(.leading)
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 128, alignment: .topLeading)
            .background(LibraryPalette.surface, in: RoundedRectangle(cornerRadius: 14))
            .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(.black.opacity(0.08)) }
        }
        .buttonStyle(.plain)
    }

    private func editingList(_ items: [CollectionItem]) -> some View {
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
    }

    private func withEditors<Content: View>(_ content: Content) -> some View {
        content.sheet(isPresented: $writing) {
            NavigationStack {
                TextEditor(text: $draft).padding()
                    .libraryBackground()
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
            .libraryBackground()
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
