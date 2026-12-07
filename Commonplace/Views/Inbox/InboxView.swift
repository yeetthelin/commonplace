import CommonplaceCore
import PhotosUI
import SwiftData
import SwiftUI

/// Captures that belong to no collection, newest first (design.md §7.1, §7.3).
struct InboxView: View {
    @Environment(AppServices.self) private var services
    @Query(sort: \Capture.importedAt, order: .reverse) private var captures: [Capture]

    @State private var pickerSelection: [PhotosPickerItem] = []
    @State private var isImporting = false
    @State private var failedImportCount = 0
    @State private var pendingDeletion: Capture?
    @State private var filing: Capture?
    @State private var reviewing: Capture?
    @State private var errorMessage: String?

    /// Inbox is a query, not a stored flag: captures with zero memberships.
    private var inboxCaptures: [Capture] {
        captures.filter { $0.items.isEmpty }
    }

    var body: some View {
        RoutedStack(acceptsDeepLinks: true) {
            Group {
                if inboxCaptures.isEmpty && !isImporting {
                    emptyState
                } else {
                    InboxGrid(captures: inboxCaptures, onFile: { filing = $0 }, onDelete: { pendingDeletion = $0 })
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
        .sheet(item: $reviewing, onDismiss: { reviewing = nil }) { capture in
            ImportReview(capture: capture)
        }
        .sheet(item: $filing) { capture in
            CollectionPickerSheet(
                onPick: { file(capture, in: $0) },
                onCreateFailed: { errorMessage = "The collection couldn't be created." }
            )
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
        var imported: [Capture] = []
        for item in items {
            do {
                guard let data = try await item.loadTransferable(type: Data.self) else {
                    failures += 1
                    continue
                }
                imported.append(try services.importService.importImage(data: data))
            } catch {
                failures += 1
            }
        }
        if failures == 0, imported.count == 1 {
            reviewing = imported.first
        } else if failures > 0 {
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
    }
}

private struct ImportReview: View {
    let capture: Capture
    @Query(sort: \CommonplaceCore.Collection.name) private var collections: [CommonplaceCore.Collection]
    @Environment(AppServices.self) private var services
    @Environment(\.dismiss) private var dismiss
    @State private var selected: CommonplaceCore.Collection?
    @State private var title = ""
    @State private var note = ""
    @State private var failed = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ThumbnailImage(filename: capture.thumbFilename)
                        .frame(height: 180)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                        .accessibilityLabel("Imported screenshot")
                    switch capture.ocrStatus {
                    case .pending: ProgressView("Reading screenshot")
                    case .done: Label("Saved to Inbox", systemImage: "checkmark")
                    case .failed: Label("Couldn’t read the text", systemImage: "text.viewfinder")
                    }
                }
                Section("Optional details") {
                    TextField("Title", text: $title)
                    TextField("Why did you save it?", text: $note, axis: .vertical)
                    Picker("Collection", selection: $selected) {
                        Text("Inbox").tag(nil as CommonplaceCore.Collection?)
                        ForEach(collections) { collection in
                            Text(collection.name).tag(Optional(collection))
                        }
                    }
                }
            }
            .libraryBackground()
            .navigationTitle("Review screenshot")
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom) {
                Button(selected == nil ? "Keep in Inbox" : "Add to collection", action: save)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .padding(12)
                    .frame(maxWidth: .infinity)
                    .background(LibraryPalette.paper)
            }
            .alert("Couldn’t Save Changes", isPresented: $failed) { Button("OK", role: .cancel) {} }
        }
    }

    private func save() {
        do {
            let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
            let body = note.trimmingCharacters(in: .whitespacesAndNewlines)
            if !name.isEmpty, capture.title != name {
                try services.captureService.setTitle(name, for: capture)
            }
            if !body.isEmpty {
                try services.notes.addNote(body: body, to: .capture(capture))
                note = ""
            }
            if let selected, !capture.items.contains(where: { $0.collection?.id == selected.id }) {
                try services.collections.addItem(.capture(capture), to: selected)
            }
            dismiss()
        } catch {
            failed = true
        }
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
