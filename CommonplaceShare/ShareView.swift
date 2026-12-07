import SwiftUI

/// The post-save sheet from design.md §7.2. The screenshot is already saved; Done only adds the extras.
struct ShareView: View {
    @Bindable var model: ShareModel
    let onLift: () -> Void
    let onDone: () -> Void

    @State private var isNamingCollection = false
    @State private var newCollectionName = ""
    @FocusState private var isNoteFocused: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Commonplace")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                content
            }
            .padding(24)
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom) { buttons }
        .background(Color(uiColor: .systemBackground))
        .alert("New collection", isPresented: $isNamingCollection) {
            TextField("Name", text: $newCollectionName)
            Button("Cancel", role: .cancel) { newCollectionName = "" }
            Button("Add") {
                model.addNewCollection(named: newCollectionName)
                newCollectionName = ""
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        switch model.phase {
        case .saving:
            ProgressView("Saving…").frame(maxWidth: .infinity, minHeight: 200)
        case .saved(let thumbnail):
            savedHeader(thumbnail)
            VStack(alignment: .leading, spacing: 8) {
                Text("Add to collections").font(.subheadline.weight(.semibold))
                CollectionChips(
                    options: model.collections, selected: model.selected,
                    onToggle: model.toggle, onNew: { isNamingCollection = true }
                )
                Text("Optional. Leave empty to keep it in Inbox.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            if model.isNoteVisible { noteField }
            if let error = model.finishError {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote)
                    .foregroundStyle(.orange)
            }
        case .failed(let message):
            VStack(spacing: 12) {
                Label("Not saved", systemImage: "exclamationmark.triangle.fill")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.orange)
                Text(message).multilineTextAlignment(.center).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, minHeight: 200)
        }
    }

    private func savedHeader(_ thumbnail: CGImage?) -> some View {
        HStack(spacing: 12) {
            if let thumbnail {
                Image(decorative: thumbnail, scale: 1)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 64, height: 64)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            }
            VStack(alignment: .leading, spacing: 2) {
                Label("Saved", systemImage: "checkmark.circle.fill")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.green)
                Text("It's in your Inbox.").foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
    }

    private var noteField: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Note").font(.subheadline.weight(.semibold))
            TextField("Why did you save this?", text: $model.noteText, axis: .vertical)
                .lineLimit(3...6)
                .focused($isNoteFocused)
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 8).fill(.quaternary))
        }
    }

    private var buttons: some View {
        VStack(spacing: 12) {
            if model.isSaved, model.finishError == nil {
                HStack(spacing: 12) {
                    Button("Lift a detail", systemImage: "crop", action: onLift)
                        .frame(maxWidth: .infinity)
                    if !model.isNoteVisible {
                        Button("Add note", systemImage: "note.text.badge.plus") {
                            model.isNoteVisible = true
                            isNoteFocused = true
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                .buttonStyle(.bordered)
            }
            Button(action: onDone) {
                Text(model.finishError == nil ? "Done" : "Close").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .disabled(!isDoneEnabled)
        }
        .controlSize(.large)
        .padding(.horizontal, 24)
        .padding(.vertical, 12)
        .background(.bar)
    }

    private var isDoneEnabled: Bool {
        if case .saving = model.phase { return false }
        return true
    }
}

#Preview("Saved") {
    let model = ShareModel()
    model.phase = .saved(thumbnail: nil)
    model.collections = [
        .init(id: UUID(), name: "Receipts 2026", isNew: false),
        .init(id: UUID(), name: "ID Chair Project", isNew: false),
        .init(id: UUID(), name: "Tools for Thought references", isNew: false)
    ]
    return ShareView(model: model, onLift: {}, onDone: {})
}

#Preview("Failed") {
    let model = ShareModel()
    model.phase = .failed(message: "Couldn't read the shared image.")
    return ShareView(model: model, onLift: {}, onDone: {})
}
