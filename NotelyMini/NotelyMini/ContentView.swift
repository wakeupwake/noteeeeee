import SwiftUI

struct ContentView: View {
    private static let quips = ["keep noting", "type more", "r u done already?", "that's it?"]

    @State private var store = NotesStore()
    @State private var editor: EditorSession?
    @State private var collapsedTitle = false
    @State private var quipIndex = -1
    @State private var selecting = false
    @State private var selected = Set<UUID>()
    @State private var batch: MarkdownBatch?
    @State private var exportError: String?
    @AppStorage("collapsedFolderIDs") private var collapsedFolderIDs = ""

    var body: some View {
        NavigationStack {
            Group {
                if store.loadError != nil {
                    ContentUnavailableView(
                        "Couldn't open notes",
                        systemImage: "exclamationmark.triangle",
                        description: Text("The existing notes file has not been changed.")
                    )
                } else {
                    notesList
                }
            }
            .fontDesign(.rounded)
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    if selecting {
                        Text("\(selected.count) selected")
                            .font(.system(.headline, design: .rounded))
                            .lineLimit(1)
                    } else if collapsedTitle {
                        Text(Self.quips[max(0, quipIndex)])
                            .font(.system(.headline, design: .rounded))
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                            .accessibilityIdentifier("compact-quip")
                    }
                }
                ToolbarItem(placement: .topBarLeading) {
                    if selecting {
                        Button("Cancel", action: endSelection)
                    } else if !activeNotes.isEmpty {
                        Button("Select") { selecting = true }
                            .accessibilityIdentifier("select-notes")
                    }
                }
                ToolbarItem(placement: .primaryAction) {
                    if selecting {
                        Button(action: exportSelected) {
                            Label("Export Selected", systemImage: "square.and.arrow.up")
                        }
                        .disabled(selected.isEmpty)
                        .accessibilityIdentifier("bulk-export")
                    } else {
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
            .navigationDestination(for: Destination.self) { _ in
                recentlyDeleted
            }
        }
        .sheet(item: $editor) { session in
            NoteView(store: store, note: session.note, isDeleted: session.isDeleted)
        }
        .sheet(item: $batch) { prepared in
            MarkdownFilesPicker(files: prepared.files) { exported in
                batch = nil
                if exported { endSelection() }
            }
            .onDisappear { prepared.removeFiles() }
        }
        .alert("Couldn't export notes", isPresented: Binding(
            get: { exportError != nil },
            set: { if !$0 { exportError = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(exportError ?? "")
        }
    }

    private var notesList: some View {
        List {
            Text("noteeeee")
                .font(.system(.largeTitle, design: .rounded, weight: .heavy))
                .accessibilityAddTraits(.isHeader)
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
                .onGeometryChange(for: Bool.self) { geometry in
                    geometry.frame(in: .named("notes-viewport")).maxY <= 8
                } action: { isCollapsed in
                    if isCollapsed && !collapsedTitle {
                        quipIndex = (quipIndex + 1) % Self.quips.count
                    }
                    collapsedTitle = isCollapsed
                }
            if !looseNotes.isEmpty {
                Section {
                    ForEach(looseNotes) { note in row(note) }
                }
            }
            ForEach(folders) { folder in
                Section {
                    Button {
                        toggleFolder(folder.id)
                    } label: {
                        HStack {
                            Label(folder.name, systemImage: folderIsCollapsed(folder.id) ? "folder" : "folder.fill")
                                .font(.headline)
                            Spacer()
                            Image(systemName: folderIsCollapsed(folder.id) ? "chevron.right" : "chevron.down")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .tint(.primary)
                    .accessibilityIdentifier("folder-\(folder.name)")
                    .accessibilityValue(folderIsCollapsed(folder.id) ? "Collapsed" : "Expanded")
                    if !folderIsCollapsed(folder.id) {
                        ForEach(folder.notes) { note in row(note) }
                    }
                }
            }
            if looseNotes.isEmpty && folders.isEmpty {
                Section {
                    Text("Nothing yet. Tap + and make it count.")
                        .foregroundStyle(.secondary)
                }
            }
            Section {
                NavigationLink(value: Destination.recentlyDeleted) {
                    Label("Recently Deleted", systemImage: "trash")
                }
                .disabled(selecting)
                .accessibilityIdentifier("recently-deleted")
            }
        }
        .listStyle(.insetGrouped)
        .coordinateSpace(name: "notes-viewport")
    }

    private var recentlyDeleted: some View {
        Group {
            if store.recentlyDeleted.isEmpty {
                ContentUnavailableView("Nothing recently deleted", systemImage: "trash")
            } else {
                List(store.recentlyDeleted) { entry in row(entry.note, isDeleted: true) }
                    .listStyle(.insetGrouped)
            }
        }
        .fontDesign(.rounded)
        .navigationTitle("Recently Deleted")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var looseNotes: [Note] {
        store.personalEntries.compactMap { entry in
            if case .note(let note) = entry { return note }
            return nil
        } + store.archivedNotes
    }

    private var folders: [NoteFolder] {
        store.personalEntries.compactMap { entry in
            if case .folder(let folder) = entry { return folder }
            return nil
        }
    }

    private var activeNotes: [Note] { looseNotes + folders.flatMap(\.notes) }

    private func endSelection() {
        selected.removeAll()
        selecting = false
    }

    private func exportSelected() {
        let notes = activeNotes.filter { selected.contains($0.id) }
        guard !notes.isEmpty else { return }
        do {
            batch = try MarkdownBatch(notes: notes)
        } catch {
            exportError = error.localizedDescription
        }
    }

    private func folderIsCollapsed(_ id: UUID) -> Bool {
        collapsedFolderIDs.split(separator: ",").contains(Substring(id.uuidString))
    }

    private func toggleFolder(_ id: UUID) {
        var ids = Set(collapsedFolderIDs.split(separator: ",").map(String.init))
        if ids.remove(id.uuidString) == nil { ids.insert(id.uuidString) }
        collapsedFolderIDs = ids.sorted().joined(separator: ",")
    }

    private func row(_ note: Note, isDeleted: Bool = false) -> some View {
        let canSelect = selecting && !isDeleted
        let isSelected = canSelect && selected.contains(note.id)
        return Button {
            if canSelect {
                if selected.remove(note.id) == nil { selected.insert(note.id) }
            } else {
                editor = EditorSession(note: note, isDeleted: isDeleted)
            }
        } label: {
            HStack(spacing: 12) {
                if canSelect {
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
                        .accessibilityHidden(true)
                }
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
                Spacer(minLength: 0)
            }
        }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .tint(.primary)
    }

    private enum Destination: Hashable { case recentlyDeleted }

    private struct EditorSession: Identifiable {
        let id = UUID()
        var note: Note? = nil
        var isDeleted = false
    }
}
