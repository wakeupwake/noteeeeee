import SwiftUI

struct ContentView: View {
    @State private var store = NotesStore()
    @State private var editor: EditorSession?

    var body: some View {
        NavigationStack {
            Group {
                if store.loadError != nil {
                    ContentUnavailableView(
                        "Couldn't open notes",
                        systemImage: "exclamationmark.triangle",
                        description: Text("The existing notes file has not been changed.")
                    )
                } else if store.personalEntries.isEmpty && store.archivedNotes.isEmpty && store.recentlyDeleted.isEmpty {
                    ContentUnavailableView(
                        "No notes yet",
                        systemImage: "note.text",
                        description: Text("Tap + to write a note.")
                    )
                } else {
                    notesList
                }
            }
            .navigationTitle("Notes")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        editor = EditorSession()
                    } label: {
                        Label("New Note", systemImage: "plus")
                    }
                    .accessibilityIdentifier("new-note")
                    .disabled(store.loadError != nil)
                }
            }
        }
        .sheet(item: $editor) { session in
            NoteView(store: store, note: session.note, isDeleted: session.isDeleted)
        }
    }

    private var notesList: some View {
        List {
            ForEach(store.personalEntries) { entry in
                switch entry {
                case .note(let note):
                    row(note)
                case .folder(let folder) where !folder.notes.isEmpty:
                    Section(folder.name) {
                        ForEach(folder.notes) { row($0) }
                    }
                case .folder:
                    EmptyView()
                }
            }
            if !store.archivedNotes.isEmpty {
                DisclosureGroup("Archive") {
                    ForEach(store.archivedNotes) { row($0) }
                }
            }
            if !store.recentlyDeleted.isEmpty {
                DisclosureGroup("Recently Deleted") {
                    ForEach(store.recentlyDeleted) { row($0.note, isDeleted: true) }
                }
            }
        }
    }

    private func row(_ note: Note, isDeleted: Bool = false) -> some View {
        Button {
            editor = EditorSession(note: note, isDeleted: isDeleted)
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text(note.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Untitled" : note.title)
                    .font(.headline)
                    .lineLimit(1)
                if !note.body.isEmpty {
                    Text(note.body)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        }
        .tint(.primary)
    }

    private struct EditorSession: Identifiable {
        let id = UUID()
        var note: Note? = nil
        var isDeleted = false
    }
}
