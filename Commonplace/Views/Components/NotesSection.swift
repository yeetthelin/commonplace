import CommonplaceCore
import SwiftUI

/// Annotation notes on a capture or clip: tap to edit, swipe to delete, button to add.
struct NotesSection: View {
    let notes: [Note]
    let parent: Note.Parent
    let onError: (String) -> Void
    @Environment(AppServices.self) private var services
    @State private var editing: Note?
    @State private var adding = false

    var body: some View {
        Section("Notes") {
            let notes = self.notes.sorted { $0.createdAt < $1.createdAt }
            ForEach(notes) { note in
                Button { editing = note } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(note.body).foregroundStyle(.primary)
                        Text(note.createdAt, format: .dateTime.month().day().year())
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .onDelete { offsets in
                let doomed = offsets.map { notes[$0] }
                for note in doomed {
                    do { try services.notes.deleteNote(note) }
                    catch { onError("The note couldn't be deleted.") }
                }
            }
            // Presentations hang off this one row: modifiers on a List Section are copied to every row,
            // and duplicate presenters dismiss each other's sheet on the first tap.
            Button("Add note", systemImage: "plus") { adding = true }
                .sheet(isPresented: $adding) {
                    NoteEditorSheet(title: "New note") { body in
                        do { try services.notes.addNote(body: body, to: parent) }
                        catch { onError("The note couldn't be saved.") }
                    }
                }
                .sheet(item: $editing) { note in
                    NoteEditorSheet(title: "Edit note", text: note.body) { body in
                        do { try services.notes.updateNote(note, body: body) }
                        catch { onError("The note couldn't be saved.") }
                    }
                }
        }
    }
}
