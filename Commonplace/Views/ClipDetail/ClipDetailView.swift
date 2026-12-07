import CommonplaceCore
import SwiftUI

/// One clip: its crop, title, notes, collections, and text, with a backlink to its source (design.md §7.7).
struct ClipDetailView: View {
    let clip: Clip
    @Environment(AppServices.self) private var services
    @Environment(\.dismiss) private var dismiss
    @Environment(Navigator.self) private var navigator: Navigator?
    @State private var titleDraft = ""
    @FocusState private var titleFocused: Bool
    @State private var didLoad = false
    @State private var confirmingDelete = false
    @State private var errorMessage: String?

    var body: some View {
        List {
            Section {
                ClipImageView(clip: clip)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            }
            if clip.capture != nil {
                Section {
                    Button {
                        navigator?.showSource(of: clip)
                    } label: {
                        Label("View in source", systemImage: "arrow.up.left.and.arrow.down.right")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                }
            }
            Section("Title") {
                TextField("Add a title", text: $titleDraft)
                    .focused($titleFocused)
                    .submitLabel(.done)
                    .onSubmit(saveTitle)
            }
            NotesSection(notes: clip.notes, parent: .clip(clip), onError: { errorMessage = $0 })
            CollectionChipsSection(
                items: clip.items,
                target: .clip(clip),
                emptyFooter: "Not in any collection yet.",
                onOpen: { navigator?.open(.collection($0)) },
                onError: { errorMessage = $0 }
            )
            RecognizedTextSection(text: clip.ocrText, status: .done)
            Section {
                Button("Delete clip", role: .destructive) { confirmingDelete = true }
            } footer: {
                Text("The source screenshot is kept.")
            }
        }
        .navigationTitle(clip.title ?? "Clip")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: titleFocused) { _, focused in
            if !focused { saveTitle() }
        }
        .onAppear {
            guard !didLoad else { return }
            didLoad = true
            titleDraft = clip.title ?? ""
        }
        .onDisappear(perform: saveTitle)
        .confirmationDialog("Delete this clip?", isPresented: $confirmingDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive, action: delete)
        } message: {
            Text("Its notes and collection memberships are deleted too.")
        }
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

    private func saveTitle() {
        guard !clip.isDeleted else { return }
        let trimmed = titleDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed != (clip.title ?? "") else { return }
        do {
            try services.clipService.setTitle(trimmed, for: clip)
        } catch {
            titleDraft = clip.title ?? ""
            errorMessage = "The title couldn't be saved."
        }
    }

    private func delete() {
        do {
            try services.clipService.deleteClip(clip)
            dismiss()
        } catch {
            errorMessage = "The clip couldn't be deleted."
        }
    }
}

/// The clip cropped from the full-resolution source.
private struct ClipImageView: View {
    let clip: Clip
    @Environment(AppServices.self) private var services
    @State private var image: CGImage?
    @State private var failed = false

    var body: some View {
        Group {
            if let image {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    // Rounded and inset so the List's card corners never cut into the crop.
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .padding(.vertical, 8)
            } else {
                RoundedRectangle(cornerRadius: 10)
                    .fill(.quaternary)
                    .frame(height: 200)
                    .overlay {
                        if failed {
                            Label("Image unavailable", systemImage: "exclamationmark.triangle")
                                .foregroundStyle(.secondary)
                        } else {
                            ProgressView()
                        }
                    }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: 420)
        .accessibilityLabel(clip.title ?? "Clip")
        .task(id: clip.id) {
            guard let capture = clip.capture else { failed = true; return }
            image = await DisplayImage.crop(filename: capture.imageFilename, rect: clip.rect, store: services.imageStore)
            failed = image == nil
        }
    }
}
