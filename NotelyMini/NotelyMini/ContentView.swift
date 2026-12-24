import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    private static let quips = ["keep noting", "type more", "r u done already?", "that's it?"]

    @State private var store = NotesStore()
    @State private var editor: EditorSession?
    @State private var collapsedTitle = false
    @State private var quipIndex = -1
    @State private var selected = Set<UUID>()
    @State private var dropTarget: UUID?
    @State private var batch: MarkdownBatch?
    @State private var issue: Issue?
    @AppStorage("collapsedFolderIDs") private var collapsedFolderIDs = ""
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .largeTitle) private var titleCollapseOffset = 48.0

    private var selecting: Bool { !selected.isEmpty }
    private var motion: Animation? { reduceMotion ? nil : .smooth(duration: 0.30) }
    private var chrome: Animation? { reduceMotion ? nil : .easeInOut(duration: 0.22) }
    private var background: Color { Color(uiColor: .systemGroupedBackground) }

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
                    notebook
                }
            }
            .fontDesign(.rounded)
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    ZStack {
                        Text(Self.quips[max(0, quipIndex)])
                            .opacity(!selecting && collapsedTitle ? 1 : 0)
                            .accessibilityHidden(selecting || !collapsedTitle)
                            .accessibilityIdentifier("compact-quip")
                        Text("\(selected.count) selected")
                            .contentTransition(.numericText())
                            .opacity(selecting ? 1 : 0)
                            .accessibilityHidden(!selecting)
                    }
                    .font(.system(.headline, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .animation(chrome, value: collapsedTitle)
                }
                ToolbarItem(placement: .topBarLeading) {
                    if selecting {
                        Button(action: endSelection) {
                            Label("Cancel Selection", systemImage: "xmark")
                        }
                        .accessibilityIdentifier("cancel-selection")
                    }
                }
                ToolbarItem(placement: .primaryAction) {
                    if selecting {
                        Button(action: exportSelected) {
                            Label("Export Selected", systemImage: "square.and.arrow.up")
                        }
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
            .navigationDestination(for: Destination.self) { _ in recentlyDeleted }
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
        .alert(item: $issue) { issue in
            Alert(title: Text(issue.title), message: Text(issue.message), dismissButton: .default(Text("OK")))
        }
    }

    private var notebook: some View {
        scrollTrackingTitle
            .background(background.ignoresSafeArea())
    }

    @ViewBuilder private var scrollTrackingTitle: some View {
        if #available(iOS 18, *) {
            notebookScroll
                .onScrollGeometryChange(for: Bool.self) { geometry in
                    geometry.contentOffset.y + geometry.contentInsets.top >= titleCollapseOffset
                } action: { _, collapsed in
                    setTitleCollapsed(collapsed)
                }
        } else {
            notebookScroll
        }
    }

    private var notebookScroll: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 23) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("noteeeee")
                        .font(.system(.largeTitle, design: .rounded, weight: .heavy))
                        .accessibilityAddTraits(.isHeader)
                    if !looseNotes.isEmpty {
                        noteCard(looseNotes)
                    } else if folders.isEmpty {
                        Text("Tap + to write a note.")
                            .foregroundStyle(.secondary)
                            .padding(.top, 4)
                    }
                }
                ForEach(folders) { folder in folderSection(folder) }
                NavigationLink(value: Destination.recentlyDeleted) {
                    HStack {
                        Text("Recently Deleted").font(.body)
                        Spacer()
                        Image(systemName: "chevron.right").font(.caption.weight(.semibold))
                    }
                    .frame(minHeight: 50)
                    .padding(.horizontal, 18)
                    .contentShape(Rectangle())
                    .background(cardBackground)
                }
                .buttonStyle(.plain)
                .disabled(selecting)
                .accessibilityIdentifier("recently-deleted")
            }
            .padding(.horizontal, 18)
            .padding(.top, 5)
            .padding(.bottom, 24)
            .onGeometryChange(for: Bool.self) { geometry in
                geometry.frame(in: .named("notes-viewport")).minY <= -titleCollapseOffset
            } action: { collapsed in
                if #unavailable(iOS 18) { setTitleCollapsed(collapsed) }
            }
        }
        .coordinateSpace(name: "notes-viewport")
    }

    private func setTitleCollapsed(_ collapsed: Bool) {
        guard collapsed != collapsedTitle else { return }
        if collapsed { quipIndex = (quipIndex + 1) % Self.quips.count }
        collapsedTitle = collapsed
    }

    private func folderSection(_ folder: NoteFolder) -> some View {
        let isCollapsed = folderIsCollapsed(folder.id)
        let isTarget = dropTarget == folder.id
        return VStack(alignment: .leading, spacing: 5) {
            Button {
                withAnimation(motion) { setFolder(folder.id, collapsed: !isCollapsed) }
            } label: {
                HStack {
                    Text(folder.name).font(.subheadline.weight(.semibold))
                    Spacer()
                    Image(systemName: "chevron.down")
                        .font(.caption.weight(.semibold))
                        .rotationEffect(.degrees(isCollapsed ? 0 : 180))
                        .accessibilityHidden(true)
                }
                .foregroundStyle(isTarget ? Color.accentColor : Color.secondary)
                .frame(minHeight: 35)
                .padding(.horizontal, 18)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("folder-\(folder.name)")
            .accessibilityValue(isCollapsed ? "Collapsed" : "Expanded")
            if !isCollapsed && !folder.notes.isEmpty {
                noteCard(folder.notes)
                    .transition(.opacity.combined(with: .offset(y: -5)))
            }
        }
        .background {
            if isTarget {
                RoundedRectangle(cornerRadius: 24).fill(Color.accentColor.opacity(0.12))
            }
        }
        .dropDestination(for: NoteDrag.self) { items, _ in
            guard let item = items.first, !selecting else { return false }
            return move(item.id, into: folder.id)
        } isTargeted: { hovering in
            withAnimation(chrome) {
                if hovering { dropTarget = folder.id }
                else if dropTarget == folder.id { dropTarget = nil }
            }
        }
    }

    private var recentlyDeleted: some View {
        Group {
            if store.recentlyDeleted.isEmpty {
                Text("Nothing recently deleted")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    noteCard(store.recentlyDeleted.map(\.note), isDeleted: true)
                        .padding(18)
                }
            }
        }
        .background(background.ignoresSafeArea())
        .fontDesign(.rounded)
        .navigationTitle("Recently Deleted")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var cardBackground: some View {
        RoundedRectangle(cornerRadius: 24).fill(Color(uiColor: .secondarySystemGroupedBackground))
    }

    private func noteCard(_ notes: [Note], isDeleted: Bool = false) -> some View {
        VStack(spacing: 0) {
            ForEach(notes) { note in
                row(note, isDeleted: isDeleted)
                if note.id != notes.last?.id {
                    Divider().padding(.horizontal, 18).accessibilityHidden(true)
                }
            }
        }
        .background(cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 24))
    }

    private func row(_ note: Note, isDeleted: Bool) -> some View {
        let title = title(for: note)
        let isSelected = !isDeleted && selected.contains(note.id)
        return noteLabel(note, showSelection: selecting && !isDeleted, isSelected: isSelected)
            .background(isSelected ? Color.accentColor.opacity(0.10) : .clear)
            .overlay {
                if isDeleted {
                    rowHitArea.onTapGesture { activate(note, isDeleted: true) }
                } else {
                    HStack(spacing: 0) {
                        if selecting || folders.isEmpty {
                            rowHitArea.onTapGesture { activate(note) }
                        } else {
                            rowHitArea.onTapGesture { activate(note) }
                                .draggable(NoteDrag(id: note.id)) {
                                    noteLabel(note)
                                        .frame(width: 224)
                                        .background(cardBackground)
                                        .clipShape(RoundedRectangle(cornerRadius: 24))
                                }
                        }
                        rowHitArea.gesture(
                            LongPressGesture(minimumDuration: 0.38, maximumDistance: 12)
                                .exclusively(before: TapGesture())
                                .onEnded { value in
                                    switch value {
                                    case .first(true): toggleSelection(note.id)
                                    case .second: activate(note)
                                    default: break
                                    }
                                }
                        )
                    }
                    .accessibilityHidden(true)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(note.body.isEmpty ? title : "\(title), \(note.body)")
            .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction { activate(note, isDeleted: isDeleted) }
            .accessibilityActions {
                if !isDeleted {
                    Button(isSelected ? "Deselect Note" : "Select Note") { toggleSelection(note.id) }
                }
            }
    }

    private var rowHitArea: some View {
        Color.clear.frame(maxWidth: .infinity, maxHeight: .infinity).contentShape(Rectangle())
    }

    private func noteLabel(_ note: Note, showSelection: Bool = false, isSelected: Bool = false) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title(for: note)).font(.headline).lineLimit(1)
                if !note.body.isEmpty {
                    Text(note.body).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            if showSelection {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
                    .transition(.opacity.combined(with: .scale(scale: 0.85)))
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 11)
        .frame(minHeight: 48)
    }

    private func title(for note: Note) -> String {
        note.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Untitled" : note.title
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

    private func activate(_ note: Note, isDeleted: Bool = false) {
        if selecting && !isDeleted { toggleSelection(note.id) }
        else { editor = EditorSession(note: note, isDeleted: isDeleted) }
    }

    private func toggleSelection(_ id: UUID) {
        withAnimation(chrome) {
            if selected.remove(id) == nil { selected.insert(id) }
        }
    }

    private func endSelection() { withAnimation(chrome) { selected.removeAll() } }

    private func exportSelected() {
        let notes = (looseNotes + folders.flatMap(\.notes)).filter { selected.contains($0.id) }
        guard !notes.isEmpty else { return }
        do { batch = try MarkdownBatch(notes: notes) }
        catch { issue = Issue(title: "Couldn't export notes", message: error.localizedDescription) }
    }

    private func folderIsCollapsed(_ id: UUID) -> Bool {
        collapsedFolderIDs.split(separator: ",").contains(Substring(id.uuidString))
    }

    private func setFolder(_ id: UUID, collapsed: Bool) {
        var ids = Set(collapsedFolderIDs.split(separator: ",").map(String.init))
        if collapsed { ids.insert(id.uuidString) } else { ids.remove(id.uuidString) }
        collapsedFolderIDs = ids.sorted().joined(separator: ",")
    }

    private func move(_ noteID: UUID, into folderID: UUID) -> Bool {
        do {
            return try withAnimation(motion) {
                dropTarget = nil
                guard try store.move(noteID: noteID, into: folderID) else { return false }
                setFolder(folderID, collapsed: false)
                return true
            }
        } catch {
            issue = Issue(title: "Couldn't move note", message: error.localizedDescription)
            return false
        }
    }

    private enum Destination: Hashable { case recentlyDeleted }
    private struct EditorSession: Identifiable {
        let id = UUID()
        var note: Note? = nil
        var isDeleted = false
    }
    private struct Issue: Identifiable {
        let id = UUID()
        let title: String
        let message: String
    }
}

private struct NoteDrag: Codable, Transferable {
    let id: UUID
    private static let type = UTType(exportedAs: "com.notely.mini.note-drag", conformingTo: .data)

    static var transferRepresentation: some TransferRepresentation {
        CodableRepresentation(contentType: type).visibility(.ownProcess)
    }
}
