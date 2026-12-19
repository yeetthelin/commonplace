import CommonplaceCore
import SwiftData
import SwiftUI

/// The hub for one screenshot (design.md §7.5).
struct CaptureDetailView: View {
    let capture: Capture
    @Environment(AppServices.self) private var services
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var titleDraft = ""
    @FocusState private var titleFocused: Bool
    @State private var previousOpen: Date?
    @State private var didMarkOpened = false
    @State private var errorMessage: String?
    @Environment(Navigator.self) private var navigator: Navigator?
    @State private var showsSourceMap = true
    @State private var lifting = false
    @State private var savedClip: Clip?
    @State private var selectedClipID: UUID?
    @State private var notingClip: Clip?
    @State private var filingClip: Clip?
    @State private var filedCollectionName: String?

    var body: some View {
        ScrollViewReader { proxy in
            captureContents
                .onChange(of: navigator?.highlightedClipID, initial: true) { _, clipID in
                    guard let clipID, capture.clips.contains(where: { $0.id == clipID }) else { return }
                    showsSourceMap = true
                    selectedClipID = clipID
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
                    highlightedClipID: selectedClipID,
                    onOpenClip: { selectedClipID = $0.id }
                )
                .id(capture.id)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)

                if let url = capture.sourceURL, let scheme = url.scheme?.lowercased(),
                   ["http", "https"].contains(scheme), let host = url.host {
                    Link(destination: url) {
                        VStack(alignment: .leading, spacing: 3) {
                            Label("Open original page", systemImage: "arrow.up.right")
                            Text(host).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }

                if !capture.clips.isEmpty {
                    Toggle("Source Map", isOn: $showsSourceMap)
                }
            }
            ClipsStripSection(
                clips: capture.clips,
                selectedClipID: selectedClipID,
                onSelect: { selectedClipID = $0.id; showsSourceMap = true },
                onOpen: { navigator?.open(.clip($0)) },
                onLift: { lifting = true }
            )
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
            RecognizedTextSection(text: capture.ocrText, status: capture.ocrStatus)
            CaptureMetadataSection(capture: capture, previousOpen: previousOpen)
        }
        .navigationTitle(capture.title ?? "Screenshot")
        .navigationBarTitleDisplayMode(.inline)
        .fullScreenCover(isPresented: $lifting) {
            ClipEditorView(capture: capture) {
                selectedClipID = $0.id
                showsSourceMap = true
                savedClip = $0
                filedCollectionName = nil
                // Lifting from a collection keeps the new detail in that same collection.
                if let path = navigator?.path, path.count >= 2,
                   case .collection(let collection) = path[path.count - 2],
                   capture.items.contains(where: { $0.collection?.id == collection.id }) {
                    do {
                        try services.collections.addItem(.clip($0), to: collection)
                        filedCollectionName = collection.name
                    } catch {
                        errorMessage = "The clip was saved but couldn’t be added to the collection."
                    }
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            if let clip = savedClip {
                VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    Button {
                        savedClip = nil
                        navigator?.open(.clip(clip))
                    } label: {
                        filingPreview(clip)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Open saved clip")
                    VStack(alignment: .leading) {
                        Text("Clip saved").font(.headline)
                        Text(filedCollectionName.map { "Added to \($0)" } ?? "Saved with \(capture.title ?? "the original screenshot")")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Done") { savedClip = nil }
                }
                ViewThatFits {
                    HStack { clipSaveActions(clip) }
                    VStack(alignment: .leading) { clipSaveActions(clip) }
                }
                }
                .padding(16)
                .background(LibraryPalette.paper)
            }
        }
        .sheet(item: $filingClip) { clip in
            CollectionPickerSheet(
                excluding: Set(clip.items.compactMap { $0.collection?.id }),
                onPick: { collection in
                    do {
                        try services.collections.addItem(.clip(clip), to: collection)
                        filedCollectionName = collection.name
                    } catch {
                        errorMessage = "The clip couldn’t be added to the collection."
                    }
                },
                onCreateFailed: { errorMessage = "The collection couldn’t be created." }
            )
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

    @ViewBuilder
    private func clipSaveActions(_ clip: Clip) -> some View {
        Button(filedCollectionName == nil ? "Add to collection" : "Add to another", systemImage: "square.stack.badge.plus") { filingClip = clip }
            .buttonStyle(.borderedProminent)
        Button("Add note") { notingClip = clip }
            .buttonStyle(.bordered)
    }

    private func filingPreview(_ clip: Clip) -> some View {
        let filed = filedCollectionName != nil
        let shape = RoundedRectangle(cornerRadius: 7)
        return ZStack {
            if filed {
                shape.fill(Color.accentColor.opacity(0.14))
                    .overlay { shape.strokeBorder(Color.accentColor.opacity(0.24)) }
                    .frame(width: 38, height: 42)
                    .rotationEffect(.degrees(-13))
                    .offset(x: -5, y: -2)
                shape.fill(.white)
                    .overlay { shape.strokeBorder(Color.accentColor.opacity(0.24)) }
                    .frame(width: 38, height: 42)
                    .rotationEffect(.degrees(11))
                    .offset(x: 5, y: -2)
            }
            ClipThumbnail(clip: clip)
                .frame(width: 42, height: 44)
                .clipShape(shape)
                .overlay { shape.strokeBorder(.white, lineWidth: 2) }
                .scaleEffect(filed ? 0.83 : 1)
                .rotationEffect(.degrees(filed ? -5 : 0))
                .offset(y: filed ? 5 : 0)
        }
        .frame(width: 52, height: 52)
        .animation(reduceMotion ? nil : .spring(response: 0.36, dampingFraction: 0.76), value: filed)
        .accessibilityHidden(true)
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
