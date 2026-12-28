import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    private static let quips = ["keep noting", "type more", "r u done already?", "that's it?"]

    @State private var store = NotesStore()
    @State private var editor: EditorSession?
    @State private var collapsedTitle = false
    @State private var quipIndex = -1
    @State private var selected = Set<UUID>()
    @State private var selectedTrash = Set<UUID>()
    @State private var trashDeletion: TrashDeletion?
    @State private var dropTarget: UUID?
    @State private var batch: MarkdownBatch?
    @State private var issue: Issue?
    @State private var confirmingDelete = false
    @State private var folderToDelete: NoteFolder?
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
                ToolbarItemGroup(placement: .topBarTrailing) {
                    if selecting {
                        Button(role: .destructive) { confirmingDelete = true } label: {
                            Label("Delete Selected", systemImage: "trash")
                        }
                        .accessibilityIdentifier("bulk-delete")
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
        .confirmationDialog("Delete selected notes?", isPresented: $confirmingDelete, titleVisibility: .visible) {
            Button("Move to Recently Deleted", role: .destructive, action: deleteSelected)
            Button("Cancel", role: .cancel) {}
        }
        .alert("Delete this folder?", isPresented: Binding(
            get: { folderToDelete != nil },
            set: { if !$0 { folderToDelete = nil } }
        ), presenting: folderToDelete) { folder in
            Button("Delete Folder", role: .destructive) { deleteFolder(folder.id) }
            Button("Cancel", role: .cancel) {}
        } message: { folder in
            if !folder.notes.isEmpty { Text("Its notes will stay in the main list.") }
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
                    Text("Recently Deleted")
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .padding(.horizontal, 18)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(selecting)
                .accessibilityIdentifier("recently-deleted")
            }
            .padding(.horizontal, 18)
            .padding(.top, 5)
            .padding(.bottom, 24)
            .background(RefreshHint())
            .onGeometryChange(for: Bool.self) { geometry in
                geometry.frame(in: .named("notes-viewport")).minY <= -titleCollapseOffset
            } action: { collapsed in
                if #unavailable(iOS 18) { setTitleCollapsed(collapsed) }
            }
        }
        .coordinateSpace(name: "notes-viewport")
        .scrollBounceBehavior(.always)
        .refreshable { refreshNotes() }
    }

    @MainActor private func refreshNotes() {
        let reloaded = NotesStore()
        if let error = reloaded.loadError {
            issue = Issue(title: "Couldn't refresh notes", message: error.localizedDescription)
        } else {
            store = reloaded
            selected.formIntersection((looseNotes + folders.flatMap(\.notes)).map(\.id))
        }
    }

    private func setTitleCollapsed(_ collapsed: Bool) {
        guard collapsed != collapsedTitle else { return }
        if collapsed { quipIndex = (quipIndex + 1) % Self.quips.count }
        collapsedTitle = collapsed
    }

    private func folderSection(_ folder: NoteFolder) -> some View {
        let isCollapsed = folderIsCollapsed(folder.id)
        let isTarget = dropTarget == folder.id
        return VStack(alignment: .leading, spacing: 0) {
            Button {
                setFolder(folder.id, collapsed: !isCollapsed)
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
                .frame(minHeight: 48)
                .padding(.horizontal, 18)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("folder-\(folder.name)")
            .accessibilityValue(isCollapsed ? "Collapsed" : "Expanded")
            .contextMenu {
                Button(role: .destructive) { folderToDelete = folder } label: {
                    Label("Delete Folder", systemImage: "trash")
                }
            }
            if !folder.notes.isEmpty {
                FolderReveal(progress: isCollapsed ? 0 : 1) {
                    VStack(spacing: 0) {
                        Divider().padding(.horizontal, 18).accessibilityHidden(true)
                        noteRows(folder.notes)
                    }
                }
                .clipped()
                .allowsHitTesting(!isCollapsed)
                .accessibilityHidden(isCollapsed)
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.32), value: isCollapsed)
        .background(cardBackground)
        .overlay {
            if isTarget { cardShape.fill(Color.accentColor.opacity(0.12)).allowsHitTesting(false) }
        }
        .clipShape(cardShape)
        .dropDestination(for: NoteDrag.self) { items, _ in
            move(Set(items.flatMap(\.ids)), into: folder.id)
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
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                if !selectedTrash.isEmpty {
                    Button(action: clearTrashSelection) {
                        Label("Cancel Selection", systemImage: "xmark")
                    }
                    .accessibilityIdentifier("cancel-trash-selection")
                }
                Button(role: .destructive, action: requestTrashDeletion) {
                    Label(selectedTrash.isEmpty ? "Delete All" : "Delete Selected", systemImage: "trash")
                }
                .accessibilityIdentifier("trash-delete")
                .disabled(store.recentlyDeleted.isEmpty)
            }
        }
        .alert("Delete notes permanently?", isPresented: Binding(
            get: { trashDeletion != nil },
            set: { if !$0 { trashDeletion = nil } }
        ), presenting: trashDeletion) { request in
            Button(request.all ? "Delete All" : "Delete Selected", role: .destructive) {
                permanentlyDelete(request)
            }
            Button("Cancel", role: .cancel) {}
        } message: { request in
            Text("\(request.ids.count) notes will be deleted permanently and can’t be restored.")
        }
        .onDisappear(perform: clearTrashSelection)
    }

    private func requestTrashDeletion() {
        let available = Set(store.recentlyDeleted.map(\.id))
        let all = selectedTrash.isEmpty
        let ids = all ? available : selectedTrash.intersection(available)
        guard !ids.isEmpty else { return }
        trashDeletion = TrashDeletion(ids: ids, all: all)
    }

    private func permanentlyDelete(_ request: TrashDeletion) {
        do {
            try withAnimation(motion) { try store.permanentlyDelete(noteIDs: request.ids) }
            clearTrashSelection()
        } catch {
            issue = Issue(title: "Couldn't delete notes", message: error.localizedDescription)
        }
    }

    private func clearTrashSelection() {
        withAnimation(chrome) { selectedTrash.removeAll() }
    }

    private var cardShape: RoundedRectangle { RoundedRectangle(cornerRadius: 24) }

    private var cardBackground: some View { cardShape.fill(Color(uiColor: .secondarySystemGroupedBackground)) }

    private func noteCard(_ notes: [Note], isDeleted: Bool = false) -> some View {
        noteRows(notes, isDeleted: isDeleted)
            .background(cardBackground)
            .clipShape(cardShape)
    }

    private func noteRows(_ notes: [Note], isDeleted: Bool = false) -> some View {
        VStack(spacing: 0) {
            ForEach(notes) { note in
                row(note, isDeleted: isDeleted)
                if note.id != notes.last?.id {
                    Divider().padding(.horizontal, 18).accessibilityHidden(true)
                }
            }
        }
    }

    private func row(_ note: Note, isDeleted: Bool) -> some View {
        let title = title(for: note)
        let selection = isDeleted ? selectedTrash : selected
        let isSelected = selection.contains(note.id)
        return noteLabel(note, showSelection: !selection.isEmpty, isSelected: isSelected)
            .background(isSelected ? Color.accentColor.opacity(0.10) : .clear)
            .overlay {
                if isDeleted {
                    HStack(spacing: 0) {
                        rowHitArea.onTapGesture { activate(note, isDeleted: true) }
                        rowHitArea.gesture(selectionGesture(for: note, isDeleted: true))
                    }
                    .accessibilityHidden(true)
                } else {
                    GeometryReader { geometry in
                        HStack(spacing: 0) {
                            if folders.isEmpty || (selecting && !isSelected) {
                                rowHitArea.onTapGesture { activate(note) }
                            } else {
                                let ids: Set<UUID> = isSelected ? selected : [note.id]
                                rowHitArea.onTapGesture { activate(note) }
                                    .draggable(NoteDrag(ids: Array(ids))) {
                                        dragPreview(note, count: ids.count, width: geometry.size.width)
                                    }
                            }
                            rowHitArea.gesture(selectionGesture(for: note))
                        }
                    }
                    .accessibilityHidden(true)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(note.body.isEmpty ? title : "\(title), \(note.body)")
            .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction { activate(note, isDeleted: isDeleted) }
            .accessibilityActions {
                Button(isSelected ? "Deselect Note" : "Select Note") { toggleSelection(note.id, isDeleted: isDeleted) }
            }
    }

    private func selectionGesture(for note: Note, isDeleted: Bool = false) -> some Gesture {
        LongPressGesture(minimumDuration: 0.38, maximumDistance: 12)
            .exclusively(before: TapGesture())
            .onEnded { value in
                switch value {
                case .first(true): toggleSelection(note.id, isDeleted: isDeleted)
                case .second: activate(note, isDeleted: isDeleted)
                default: break
                }
            }
    }

    private var rowHitArea: some View {
        Color.clear.frame(maxWidth: .infinity, maxHeight: .infinity).contentShape(Rectangle())
    }

    private func dragPreview(_ note: Note, count: Int, width: CGFloat) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                Text(title(for: note)).font(.title2.weight(.semibold)).lineLimit(1)
                if !note.body.isEmpty {
                    Text(note.body).font(.body).foregroundStyle(.secondary).lineLimit(2)
                }
            }
            Spacer(minLength: 0)
            if count > 1 {
                Text("\(count)")
                    .font(.system(.caption, design: .rounded).weight(.bold))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(.quaternary, in: Capsule())
            }
        }
        .fontDesign(.rounded)
        .padding(.horizontal, 18)
        .padding(.vertical, 15)
        .frame(width: max(1, width))
        .background(cardBackground)
        .clipShape(cardShape)
        .contentShape(.dragPreview, cardShape)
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
        if isDeleted ? !selectedTrash.isEmpty : selecting {
            toggleSelection(note.id, isDeleted: isDeleted)
        } else {
            editor = EditorSession(note: note, isDeleted: isDeleted)
        }
    }

    private func toggleSelection(_ id: UUID, isDeleted: Bool = false) {
        withAnimation(chrome) {
            if isDeleted {
                if selectedTrash.remove(id) == nil { selectedTrash.insert(id) }
            } else if selected.remove(id) == nil {
                selected.insert(id)
            }
        }
    }

    private func endSelection() { withAnimation(chrome) { selected.removeAll() } }

    private func deleteFolder(_ id: UUID) {
        do {
            try withAnimation(motion) {
                try store.deleteFolder(id: id)
                setFolder(id, collapsed: false)
            }
        } catch {
            issue = Issue(title: "Couldn't delete folder", message: error.localizedDescription)
        }
    }

    private func deleteSelected() {
        do {
            try withAnimation(motion) { try store.delete(noteIDs: selected) }
            endSelection()
        } catch {
            issue = Issue(title: "Couldn't delete notes", message: error.localizedDescription)
        }
    }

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

    private func move(_ noteIDs: Set<UUID>, into folderID: UUID) -> Bool {
        do {
            return try withAnimation(motion) {
                dropTarget = nil
                guard try store.move(noteIDs: noteIDs, into: folderID) else { return false }
                setFolder(folderID, collapsed: false)
                selected.subtract(noteIDs)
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
    private struct TrashDeletion {
        let ids: Set<UUID>
        let all: Bool
    }

    private struct Issue: Identifiable {
        let id = UUID()
        let title: String
        let message: String
    }
}

// Measure the fully laid-out rows, but report only the currently revealed height.
private struct FolderReveal: Layout {
    var progress: CGFloat

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let size = subviews.first?.sizeThatFits(.init(width: proposal.width, height: nil)) ?? .zero
        return CGSize(width: size.width, height: size.height * min(1, max(0, progress)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, anchor: .topLeading, proposal: .init(width: bounds.width, height: nil))
    }
}

// Keep the hint in the UIKit scroll view so it can update during touch tracking.
private struct RefreshHint: UIViewRepresentable {
    func makeUIView(context: Context) -> Probe { Probe() }
    func updateUIView(_ uiView: Probe, context: Context) {}

    final class Probe: UIView {
        private let quips = ["release it already", "it's enough", "alright stop it"]
        private var nextQuip = 0
        private var startTimer: Timer?
        private weak var scroll: UIScrollView?
        private let label = UILabel()

        override func didMoveToWindow() {
            super.didMoveToWindow()
            scroll?.panGestureRecognizer.removeTarget(self, action: #selector(trackPull))
            endPull()
            label.removeFromSuperview()
            scroll = nil
            guard window != nil else { return }
            var ancestor = superview
            while let view = ancestor, !(view is UIScrollView) { ancestor = view.superview }
            guard let scroll = ancestor as? UIScrollView else { return }
            self.scroll = scroll
            label.textAlignment = .center
            label.textColor = .secondaryLabel
            let base = UIFont.preferredFont(forTextStyle: .caption1)
            if let rounded = base.fontDescriptor.withDesign(.rounded) {
                label.font = UIFont(descriptor: rounded, size: 0)
            } else {
                label.font = base
            }
            label.adjustsFontForContentSizeCategory = true
            label.isUserInteractionEnabled = false
            label.accessibilityIdentifier = "refresh-quip"
            scroll.addSubview(label)
            scroll.panGestureRecognizer.addTarget(self, action: #selector(trackPull))
        }

        @objc private func trackPull() {
            guard let scroll,
                  scroll.panGestureRecognizer.state == .changed,
                  scroll.contentOffset.y < -scroll.adjustedContentInset.top - 64 else {
                endPull()
                return
            }
            placeHint(in: scroll)
            guard startTimer == nil else { return }
            let timer = Timer(timeInterval: 2.4, repeats: false) { [weak self] _ in
                MainActor.assumeIsolated { self?.showHint() }
            }
            startTimer = timer
            RunLoop.main.add(timer, forMode: .common)
        }

        private func placeHint(in scroll: UIScrollView) {
            let y = scroll.bounds.minY + scroll.adjustedContentInset.top
            label.frame = CGRect(x: scroll.bounds.minX, y: y, width: scroll.bounds.width, height: 20)
        }

        private func showHint() {
            guard let scroll, scroll.panGestureRecognizer.state == .changed else { return }
            placeHint(in: scroll)
            label.text = quips[nextQuip]
            label.isHidden = false
            nextQuip = (nextQuip + 1) % quips.count
        }

        private func endPull() {
            startTimer?.invalidate()
            startTimer = nil
            label.isHidden = true
        }
    }
}

private struct NoteDrag: Codable, Transferable {
    let ids: [UUID]
    private static let type = UTType(exportedAs: "com.notely.mini.note-drag", conformingTo: .data)

    static var transferRepresentation: some TransferRepresentation {
        CodableRepresentation(contentType: type).visibility(.ownProcess)
    }
}
