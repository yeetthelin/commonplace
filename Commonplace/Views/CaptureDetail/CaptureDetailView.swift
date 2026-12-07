import CommonplaceCore
import SwiftData
import SwiftUI

/// The hub for one screenshot (design.md §7.5).
struct CaptureDetailView: View {
    let capture: Capture
    @Environment(AppServices.self) private var services
    @State private var titleDraft = ""
    @FocusState private var titleFocused: Bool
    @State private var previousOpen: Date?
    @State private var didMarkOpened = false
    @State private var errorMessage: String?
    @Environment(Navigator.self) private var navigator: Navigator?
    @State private var showsSourceMap = true
    @State private var lifting = false
    @State private var savedClip: Clip?
    @State private var notingClip: Clip?

    var body: some View {
        ScrollViewReader { proxy in
            captureContents
                .onChange(of: navigator?.highlightedClipID, initial: true) { _, clipID in
                    guard let clipID, capture.clips.contains(where: { $0.id == clipID }) else { return }
                    showsSourceMap = true
                    proxy.scrollTo(capture.id, anchor: .top)
                }
        }
    }

    private var captureContents: some View {
        List {
            Section {
                CaptureImageView(
                    capture: capture,
                    showsSourceMap: showsSourceMap,
                    highlightedClipID: navigator?.highlightedClipID,
                    onOpenClip: { navigator?.open(.clip($0)) }
                )
                .id(capture.id)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)

                if !capture.clips.isEmpty {
                    Toggle("Source Map", isOn: $showsSourceMap)
                }
            }
            Section("Title") {
                TextField("Add a title", text: $titleDraft)
                    .focused($titleFocused)
                    .submitLabel(.done)
                    .onSubmit(saveTitle)
            }
            NotesSection(notes: capture.notes, parent: .capture(capture), onError: { errorMessage = $0 })
            CollectionChipsSection(
                items: capture.items,
                target: .capture(capture),
                emptyFooter: "Not in any collection, so it stays in the Inbox.",
                onOpen: { navigator?.open(.collection($0)) },
                onError: { errorMessage = $0 }
            )
            ClipsStripSection(
                clips: capture.clips,
                onOpen: { navigator?.open(.clip($0)) },
                onLift: { lifting = true }
            )
            RecognizedTextSection(text: capture.ocrText, status: capture.ocrStatus)
            CaptureMetadataSection(capture: capture, previousOpen: previousOpen)
        }
        .navigationTitle(capture.title ?? "Screenshot")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Lift a detail", systemImage: "crop") { lifting = true }
            }
        }
        .fullScreenCover(isPresented: $lifting) {
            ClipEditorView(capture: capture) { savedClip = $0 }
        }
        .alert(
            "Clip saved",
            isPresented: Binding(get: { savedClip != nil }, set: { if !$0 { savedClip = nil } }),
            presenting: savedClip
        ) { clip in
            Button("Add note") { notingClip = clip }
            Button("Done", role: .cancel) {}
        } message: { _ in
            Text("Add a note about why this detail matters?")
        }
        .sheet(item: $notingClip) { clip in
            NoteEditorSheet(title: "Note on clip") { body in
                do { try services.notes.addNote(body: body, to: .clip(clip)) }
                catch { errorMessage = "The note couldn't be saved." }
            }
        }
        .onChange(of: titleFocused) { _, focused in
            if !focused { saveTitle() }
        }
        .onAppear(perform: markOpened)
        // Set by the share extension's "Lift a detail" (or a lift URL): open the Clip Editor once.
        .onChange(of: capture.wantsClipOnOpen, initial: true) { _, wants in
            guard wants, !capture.isDeleted else { return }
            do {
                if try services.captureService.consumeClipRequest(capture) { lifting = true }
            } catch {
                errorMessage = "The Clip Editor request couldn't be cleared."
            }
        }
        .onDisappear(perform: saveTitle)
        .alert(
            "Couldn't Save Changes",
            isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } }),
            presenting: errorMessage
        ) { _ in
            Button("OK", role: .cancel) {}
        } message: { message in
            Text(message)
        }
    }

    /// Runs once per visit: remembers the previous open date for display, then stamps `lastOpenedAt`.
    private func markOpened() {
        guard !didMarkOpened else { return }
        didMarkOpened = true
        titleDraft = capture.title ?? ""
        previousOpen = capture.lastOpenedAt
        try? services.captureService.markOpened(capture)
    }

    private func saveTitle() {
        guard !capture.isDeleted else { return }
        let trimmed = titleDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed != (capture.title ?? "") else { return }
        do {
            try services.captureService.setTitle(trimmed, for: capture)
        } catch {
            titleDraft = capture.title ?? ""
            errorMessage = "The title couldn't be saved."
        }
    }
}

#if DEBUG
#Preview {
    CaptureDetailPreview().previewEnvironment()
}

private struct CaptureDetailPreview: View {
    @Query(sort: \Capture.importedAt) private var captures: [Capture]

    var body: some View {
        RoutedStack {
            if let capture = captures.first {
                CaptureDetailView(capture: capture)
            }
        }
    }
}
#endif
