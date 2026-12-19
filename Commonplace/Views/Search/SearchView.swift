import CommonplaceCore
import SwiftData
import SwiftUI

struct SearchView: View {
    var body: some View {
        RoutedStack { SearchScreen() }
    }
}

/// The same search experience for the whole library or a single collection.
struct SearchScreen: View {
    var collection: CommonplaceCore.Collection? = nil
    @Environment(AppServices.self) private var services
    @Environment(\.modelContext) private var context
    @State private var query = ""
    @State private var outcome: Result<SearchResults, Error>?
    @State private var searchedQuery = ""
    @State private var revision = 0
    @State private var editingNote: Note?
    @State private var noteSaveFailed = false
    @Query(sort: \CommonplaceCore.Collection.name) private var collections: [CommonplaceCore.Collection]

    private struct Request: Equatable {
        let query: String
        let revision: Int
    }

    var body: some View {
        let request = Request(query: query.trimmingCharacters(in: .whitespacesAndNewlines), revision: revision)
        searchContents(for: request.query)
            .navigationTitle(collection.map { "Search \($0.name)" } ?? "Search")
            .navigationBarTitleDisplayMode(collection == nil ? .automatic : .inline)
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always),
                        prompt: collection.map { "Search \($0.name)" } ?? "Search your library")
            .sheet(item: $editingNote) { note in
                NoteEditorSheet(title: "Edit note", text: note.body) { body in
                    do { try services.notes.updateNote(note, body: body) }
                    catch { noteSaveFailed = true }
                }
            }
            .alert("The note couldn’t be saved.", isPresented: $noteSaveFailed) {
                Button("OK", role: .cancel) {}
            }
        .onReceive(NotificationCenter.default.publisher(for: ModelContext.didSave, object: context)) { _ in
            if !request.query.isEmpty { revision += 1 }
        }
        .task(id: request) { await search(request.query) }
    }

    @ViewBuilder
    private func searchContents(for query: String) -> some View {
        if query.isEmpty {
            if let collection {
                ContentUnavailableView("Search \(collection.name)", systemImage: "magnifyingglass",
                                       description: Text("Find text in screenshots, clips, and notes in this collection."))
            } else if collections.isEmpty {
                ContentUnavailableView(
                    "Search Your Library",
                    systemImage: "magnifyingglass",
                    description: Text("Try a word that appears in a screenshot.")
                )
            } else {
                List {
                    Section("Browse collections") {
                        ForEach(collections) { collection in
                            NavigationLink(value: Route.collection(collection)) {
                                Label(collection.name, systemImage: "square.stack")
                            }
                        }
                    }
                }
                .listStyle(.plain)
            }
        } else if searchedQuery != query || outcome == nil {
            ProgressView("Searching")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if case let .success(results) = outcome {
            if results.isEmpty {
                ContentUnavailableView("No matches", systemImage: "magnifyingglass",
                                       description: Text(collection == nil ? "Try another word from the screenshot." : "Try another word in this collection."))
            } else {
                resultList(results, query: query)
            }
        } else {
            ContentUnavailableView {
                Label("Search Unavailable", systemImage: "exclamationmark.circle")
            } actions: {
                Button("Try again") { revision += 1 }
            }
        }
    }

    private func search(_ query: String) async {
        guard !query.isEmpty else {
            searchedQuery = ""
            outcome = nil
            return
        }
        do { try await Task.sleep(for: .milliseconds(180)) }
        catch { return }
        guard !Task.isCancelled else { return }

        let service = SearchService(context: context)
        outcome = Result { try service.search(query, in: collection) }
        searchedQuery = query
    }

    private func resultList(_ results: SearchResults, query: String) -> some View {
        List {
            if !results.captures.isEmpty {
                Section("Screenshots") {
                    ForEach(results.captures) { capture in
                        NavigationLink(value: Route.capture(capture)) {
                            HStack(spacing: 12) {
                                ThumbnailImage(filename: capture.thumbFilename)
                                    .frame(width: 48, height: 48)
                                    .clipShape(RoundedRectangle(cornerRadius: 6))
                                    .accessibilityHidden(true)
                                resultText(
                                    title: capture.title, fallback: "Screenshot", query: query,
                                    snippet: SearchService.snippet(for: capture, matching: query)
                                )
                            }
                        }
                    }
                }
            }
            if !results.clips.isEmpty {
                Section("Clips") {
                    ForEach(results.clips) { clip in
                        NavigationLink(value: Route.clip(clip)) {
                            HStack(spacing: 12) {
                                ClipThumbnail(clip: clip, maxPixelSize: 120)
                                    .frame(width: 48, height: 48)
                                    .background(.quaternary, in: RoundedRectangle(cornerRadius: 6))
                                    .clipShape(RoundedRectangle(cornerRadius: 6))
                                    .accessibilityHidden(true)
                                resultText(
                                    title: clip.title,
                                    fallback: "Clip", query: query,
                                    context: "From \(clip.capture?.title ?? "screenshot")",
                                    snippet: SearchService.snippet(for: clip, matching: query)
                                )
                            }
                        }
                    }
                }
            }
            if !results.notes.isEmpty {
                Section("Notes") {
                    ForEach(results.notes) { note in
                        Button { editingNote = note } label: {
                            highlighted(SearchService.snippet(in: note.body, matching: query), fallback: note.body)
                                .foregroundStyle(.primary)
                                .lineLimit(2)
                        }
                    }
                }
            }
            if !results.collections.isEmpty {
                Section("Collections") {
                    ForEach(results.collections) { collection in
                        NavigationLink(value: Route.collection(collection)) {
                            HStack(spacing: 12) {
                                if let first = OrderingService.orderedItems(in: collection).first {
                                    CollectionThumbnail(item: first)
                                        .clipShape(RoundedRectangle(cornerRadius: 6))
                                        .accessibilityHidden(true)
                                }
                                highlighted(
                                    SearchService.snippet(in: collection.name, matching: query), fallback: collection.name
                                )
                                .lineLimit(2)
                            }
                        }
                    }
                }
            }
        }
        .listStyle(.plain)
        .scrollDismissesKeyboard(.interactively)
    }

    private func resultText(title: String?, fallback: String, query: String, context: String? = nil, snippet: SearchSnippet?) -> some View {
        let titleMatch = title.flatMap { SearchService.snippet(in: $0, matching: query) }
        return VStack(alignment: .leading, spacing: 4) {
            highlighted(titleMatch, fallback: title ?? fallback)
                .lineLimit(2)
            if let context {
                Text(context).font(.caption).foregroundStyle(.secondary)
            }
            if titleMatch == nil, let snippet {
                highlighted(snippet, fallback: "")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
    }

    private func highlighted(_ snippet: SearchSnippet?, fallback: String) -> Text {
        guard let snippet else { return Text(fallback) }
        var text = AttributedString(snippet.beforeMatch)
        var match = AttributedString(snippet.match)
        match.inlinePresentationIntent = .stronglyEmphasized
        text += match
        text += AttributedString(snippet.afterMatch)
        return Text(text)
    }
}

#if DEBUG
#Preview {
    SearchView().previewEnvironment()
}
#endif
