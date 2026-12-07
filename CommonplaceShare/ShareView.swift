import SwiftUI
import WebKit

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
        case .preview(let url):
            SharedPagePreview(url: url, onSave: { model.savePage($0, sourceURL: url) })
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
                if let url = model.savedPageURL {
                    Label(url.host ?? "Page link saved", systemImage: "link").font(.footnote)
                }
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
                Text(model.isSaved && model.finishError == nil ? "Done" : "Close").frame(maxWidth: .infinity)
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

private struct SharedPagePreview: View {
    let url: URL
    let onSave: (Data) -> Void
    @State private var webView = WKWebView(frame: .zero, configuration: {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        return configuration
    }())
    @State private var loaded = false
    @State private var saving = false
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(url.host ?? "Webpage", systemImage: "link").font(.headline)
            Text("Scroll to the part you want to keep. The shared page link is saved with this preview.")
                .font(.footnote).foregroundStyle(.secondary)
            PreviewWebView(webView: webView, url: url, onLoading: {
                loaded = false
                error = nil
            }, onFinish: { loaded = true }, onFailure: {
                loaded = false
                error = "This page couldn’t be loaded."
            })
            .frame(height: 320)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            if let error {
                Text(error).font(.footnote)
                Button("Reload") { webView.load(URLRequest(url: url)) }
            } else if !loaded {
                ProgressView("Loading page…")
            }
            Button("Save page preview", systemImage: "square.and.arrow.down") {
                saving = true
                Task { @MainActor in
                    defer { saving = false }
                    do {
                        let configuration = WKSnapshotConfiguration()
                        configuration.snapshotWidth = 720
                        let image = try await webView.takeSnapshot(configuration: configuration)
                        guard let data = image.pngData() else {
                            error = "The preview couldn’t be saved."
                            return
                        }
                        onSave(data)
                    } catch {
                        self.error = "The preview couldn’t be saved. Try again."
                    }
                }
            }
            .buttonStyle(.borderedProminent)
            .disabled(!loaded || saving)
        }
    }
}

private struct PreviewWebView: UIViewRepresentable {
    let webView: WKWebView
    let url: URL
    let onLoading: () -> Void
    let onFinish: () -> Void
    let onFailure: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(view: self) }

    func makeUIView(context: Context) -> WKWebView {
        webView.navigationDelegate = context.coordinator
        webView.load(URLRequest(url: url))
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {
        context.coordinator.view = self
    }

    final class Coordinator: NSObject, WKNavigationDelegate {
        var view: PreviewWebView
        init(view: PreviewWebView) { self.view = view }
        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) { view.onLoading() }
        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { view.onFinish() }
        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { view.onFailure() }
        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { view.onFailure() }
        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            let scheme = action.request.url?.scheme?.lowercased()
            decisionHandler(action.navigationType != .linkActivated && (scheme == "https" || scheme == "http") ? .allow : .cancel)
        }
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
