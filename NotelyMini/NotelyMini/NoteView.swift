import SwiftUI

struct NoteView: View {
    let store: NotesStore
    let note: Note?
    let isDeleted: Bool
    @Environment(\.dismiss) private var dismiss
    @State private var title: String
    @State private var text: String
    @State private var export: NoteExport?
    @State private var isExporting = false
    @State private var confirmDiscard = false
    @State private var confirmPermanentDelete = false
    @State private var error: String?

    init(store: NotesStore, note: Note?, isDeleted: Bool) {
        self.store = store
        self.note = note
        self.isDeleted = isDeleted
        _title = State(initialValue: note?.title ?? "")
        _text = State(initialValue: note?.body ?? "")
    }

    private var isReadOnly: Bool { isDeleted || note?.isReadOnly == true }
    private var hasChanges: Bool { title != (note?.title ?? "") || text != (note?.body ?? "") }
    private var hasText: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
            !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 12) {
                if isReadOnly {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 12) {
                            Text(title.isEmpty ? "Untitled" : title).font(.title2.bold())
                            Text(text)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                    }
                } else {
                    TextField("Title", text: $title)
                        .font(.title2.bold())
                        .accessibilityIdentifier("note-title")
                    Divider()
                    ZStack(alignment: .topLeading) {
                        if text.isEmpty {
                            Text("Write something…")
                                .foregroundStyle(.secondary)
                                .padding(.leading, 5)
                                .padding(.top, 8)
                                .allowsHitTesting(false)
                                .accessibilityHidden(true)
                        }
                        TextEditor(text: $text)
                            .scrollContentBackground(.hidden)
                            .accessibilityLabel("Note text")
                            .accessibilityIdentifier("note-body")
                    }
                }
            }
            .padding()
            .navigationTitle(isDeleted ? "Recently Deleted" : note == nil ? "New Note" : "Note")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if isDeleted, let note {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Restore") { restore(note.id) }
                            .accessibilityIdentifier("restore-note")
                    }
                }
                if !isReadOnly {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel", action: cancel)
                    }
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    if isDeleted && note != nil {
                        Button(role: .destructive) { confirmPermanentDelete = true } label: {
                            Label("Delete Permanently", systemImage: "trash")
                        }
                        .accessibilityIdentifier("permanent-delete")
                    }
                    Button {
                        export = NoteExport(title: title, body: text)
                        isExporting = true
                    } label: {
                        Label("Export Markdown", systemImage: "square.and.arrow.up")
                    }
                    .accessibilityIdentifier("note-export")
                    .disabled(!hasText)
                    Button("Done", action: finish)
                        .accessibilityIdentifier("note-done")
                }
            }
            .fileExporter(
                isPresented: $isExporting,
                document: export,
                contentType: NoteExport.markdown,
                defaultFilename: export?.filename
            ) { result in
                if case .failure(let failure) = result { error = failure.localizedDescription }
            }
            .confirmationDialog("Discard changes?", isPresented: $confirmDiscard, titleVisibility: .visible) {
                Button("Discard Changes", role: .destructive) { dismiss() }
                Button("Keep Writing", role: .cancel) {}
            }
            .alert("Delete this note permanently?", isPresented: $confirmPermanentDelete) {
                Button("Delete Permanently", role: .destructive, action: permanentlyDelete)
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This note can’t be restored.")
            }
            .alert("Couldn't complete the action", isPresented: Binding(
                get: { error != nil },
                set: { if !$0 { error = nil } }
            )) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(error ?? "")
            }
        }
        .interactiveDismissDisabled(hasChanges)
    }

    private func cancel() {
        if hasChanges { confirmDiscard = true } else { dismiss() }
    }

    private func restore(_ id: UUID) {
        do {
            try store.restore(noteID: id)
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func permanentlyDelete() {
        guard isDeleted, let note else { return }
        do {
            try store.permanentlyDelete(noteID: note.id)
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func finish() {
        guard !isReadOnly, hasChanges, note != nil || hasText else { dismiss(); return }
        do {
            try store.save(title: title, body: text, for: note?.id)
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }
}
