import CommonplaceCore
import PhotosUI
import SwiftData
import SwiftUI

/// Captures that belong to no collection, newest first (design.md §7.1, §7.3).
struct InboxView: View {
    @Environment(AppServices.self) private var services
    @Query(sort: \Capture.importedAt, order: .reverse) private var captures: [Capture]
    @Query(sort: \CommonplaceCore.Collection.name) private var collections: [CommonplaceCore.Collection]

    @State private var pickerSelection: [PhotosPickerItem] = []
    @State private var isImporting = false
    @State private var failedImportCount = 0
    @State private var pendingDeletion: Capture?
    @State private var filing: Capture?
    @State private var newCollectionName = ""
    @State private var errorMessage: String?

    /// Inbox is a query, not a stored flag: captures with zero memberships.
    private var inboxCaptures: [Capture] {
        captures.filter { $0.items.isEmpty }
    }

    var body: some View {
        NavigationStack {
            Group {
                if inboxCaptures.isEmpty && !isImporting {
                    emptyState
                } else {
                    InboxGrid(captures: inboxCaptures, onFile: {
                        newCollectionName = ""
                        filing = $0
                    }, onDelete: { pendingDeletion = $0 })
                }
            }
            .navigationTitle("Inbox")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    if isImporting {
                        ProgressView()
                    } else {
                        picker { Image(systemName: "plus") }
                            .accessibilityLabel("Import screenshots")
                    }
                }
            }
        }
        .sheet(item: $filing) { capture in
            NavigationStack {
                List {
                    ForEach(collections) { collection in
                        Button(collection.name) { file(capture, in: collection) }
                    }
                    Section("New collection") {
                        TextField("Name", text: $newCollectionName)
                        Button("Create and add") {
                            do {
                                let collection = try services.collections.createCollection(
                                    name: newCollectionName.trimmingCharacters(in: .whitespacesAndNewlines)
                                )
                                file(capture, in: collection)
                            } catch {
                                filing = nil
                                errorMessage = "The collection couldn't be created."
                            }
                        }
                        .disabled(newCollectionName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
                .navigationTitle("Add to collection")
                .toolbar { Button("Cancel") { filing = nil } }
            }
        }
        .onChange(of: pickerSelection) { _, items in
            guard !items.isEmpty else { return }
            pickerSelection = []
            Task { await importItems(items) }
        }
        .confirmationDialog(
            "Delete this screenshot?",
            isPresented: Binding(get: { pendingDeletion != nil }, set: { if !$0 { pendingDeletion = nil } }),
            titleVisibility: .visible,
            presenting: pendingDeletion
        ) { capture in
            Button("Delete", role: .destructive) { delete(capture) }
        } message: { _ in
            Text("Its clips and notes will be deleted too.")
        }
        .alert(
            "Couldn't Complete",
            isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } }),
            presenting: errorMessage
        ) { _ in
            Button("OK", role: .cancel) {}
        } message: { message in
            Text(message)
        }
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label("Inbox Is Empty", systemImage: "tray")
        } description: {
            Text("Screenshots you save land here until you file them into a collection.")
        } actions: {
            picker { Text("Import Screenshots") }
                .buttonStyle(.borderedProminent)
        }
    }

    private func picker(@ViewBuilder label: () -> some View) -> some View {
        PhotosPicker(
            selection: $pickerSelection,
            matching: .images,
            preferredItemEncoding: .current,
            label: label
        )
    }

    /// Imports one at a time so only one original image is in memory. Each is saved before OCR runs.
    private func importItems(_ items: [PhotosPickerItem]) async {
        isImporting = true
        defer { isImporting = false }
        var failures = 0
        for item in items {
            do {
                guard let data = try await item.loadTransferable(type: Data.self) else {
                    failures += 1
                    continue
                }
                try services.importService.importImage(data: data)
            } catch {
                failures += 1
            }
        }
        if failures > 0 {
            errorMessage = failures == 1
                ? "One image couldn't be imported."
                : "\(failures) images couldn't be imported."
        }
    }

    private func delete(_ capture: Capture) {
        do {
            try services.captureService.deleteCapture(capture)
        } catch {
            errorMessage = "The screenshot couldn't be deleted."
        }
    }

    private func file(_ capture: Capture, in collection: CommonplaceCore.Collection) {
        do { try services.collections.addItem(.capture(capture), to: collection) }
        catch { errorMessage = "The screenshot couldn't be added." }
        filing = nil
    }
}

#if DEBUG
#Preview("Inbox") {
    InboxView().previewEnvironment()
}

#Preview("Empty Inbox") {
    InboxView().previewEnvironment(seeded: false)
}
#endif
