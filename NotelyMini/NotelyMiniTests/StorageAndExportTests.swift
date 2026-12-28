import Foundation
import XCTest
@testable import NotelyMini

final class StorageAndExportTests: XCTestCase {
    private var directory: URL!
    private var stateURL: URL { directory.appendingPathComponent("notely-mini.json") }

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: directory)
    }

    func testOpeningAndEditingPreserveFolderArchiveTrashAndAttachmentBytes() throws {
        let attachment = NoteAttachment(kind: .drawing, fileName: "fixture.jpg")
        let folderNote = Note(title: "Folder note", body: "Original", attachments: [attachment])
        let archived = Note(title: "Archived", body: "Still here")
        let deleted = DeletedNote(
            note: Note(title: "Deleted", body: "Still here too", attachments: [attachment]),
            deletedAt: Date(timeIntervalSinceReferenceDate: 0)
        )
        let folder = NoteFolder(name: "Folder", notes: [folderNote])
        let fixture = State(personalEntries: [.folder(folder)], archivedNotes: [archived], recentlyDeleted: [deleted])
        let original = try JSONEncoder().encode(fixture)
        try original.write(to: stateURL)
        let attachments = directory.appendingPathComponent("Attachments")
        try FileManager.default.createDirectory(at: attachments, withIntermediateDirectories: false)
        let drawing = attachments.appendingPathComponent(attachment.fileName)
        let drawingBytes = Data([1, 2, 3])
        try drawingBytes.write(to: drawing)

        let store = NotesStore(documentsDirectory: directory)
        XCTAssertEqual(store.recentlyDeleted, [deleted])
        XCTAssertEqual(try Data(contentsOf: stateURL), original)
        try store.save(title: folderNote.title, body: "Edited", for: folderNote.id)

        let reloaded = try JSONDecoder().decode(State.self, from: Data(contentsOf: stateURL))
        var editedFolder = folder
        editedFolder.notes[0].body = "Edited"
        XCTAssertEqual(reloaded.personalEntries, [.folder(editedFolder)])
        XCTAssertEqual(reloaded.archivedNotes, [archived])
        XCTAssertEqual(reloaded.recentlyDeleted, [deleted])
        XCTAssertEqual(try Data(contentsOf: drawing), drawingBytes)
    }

    func testLegacyNoteArrayLoadsWithoutRewrite() throws {
        let entries: [VaultEntry] = [.note(Note(title: "Legacy", body: "Text"))]
        let original = try JSONEncoder().encode(entries)
        try original.write(to: stateURL)
        let store = NotesStore(documentsDirectory: directory)
        XCTAssertEqual(store.personalEntries, entries)
        XCTAssertEqual(try Data(contentsOf: stateURL), original)
    }

    func testUnreadableStoreCannotBeOverwrittenWithNewNote() throws {
        let original = Data("not JSON".utf8)
        try original.write(to: stateURL)
        let store = NotesStore(documentsDirectory: directory)
        XCTAssertNotNil(store.loadError)
        XCTAssertThrowsError(try store.save(title: "New", body: "Text"))
        XCTAssertEqual(try Data(contentsOf: stateURL), original)
    }

    func testMarkdownExportPreservesUnicodeAndBodyMarkdown() {
        let export = NoteExport(title: "Заметка", body: "Первый абзац\n\n- café ☕️")
        XCTAssertEqual(export.text, "# Заметка\n\nПервый абзац\n\n- café ☕️")
        XCTAssertEqual(export.filename, "Заметка")
        XCTAssertEqual(NoteExport.markdown.preferredFilenameExtension, "md")
    }

    func testMultilineTitleCannotChangeHowMarkdownBodyIsRendered() {
        let export = NoteExport(title: "Literal *title*\n```\nA & B", body: "- First item\n- Second item")
        XCTAssertEqual(export.text, "# Literal \\*title\\* \\`\\`\\` A \\& B\n\n- First item\n- Second item")
    }

    func testUntitledMarkdownDoesNotAddHeading() {
        let export = NoteExport(title: " \n", body: "Body only")
        XCTAssertEqual(export.text, "Body only")
        XCTAssertEqual(export.filename, "Note")
    }

    func testMarkdownFilenameIsSafeAndBounded() {
        let export = NoteExport(title: "../foo:bar\n" + String(repeating: "🐈", count: 100), body: "")
        XCTAssertFalse(export.filename.contains("/"))
        XCTAssertFalse(export.filename.contains(":"))
        XCTAssertFalse(export.filename.contains("\n"))
        XCTAssertFalse(export.filename.hasPrefix("."))
        XCTAssertLessThan(export.filename.utf8.count, 200)
    }

    func testBatchWritesSeparateFilesAndKeepsSameNameNotes() throws {
        let batch = try MarkdownBatch(notes: [
            Note(title: "Draft", body: "First body"),
            Note(title: "draft", body: "Second body"),
            Note(title: "Draft (2)", body: "Third body")
        ], parentDirectory: directory)
        XCTAssertEqual(batch.files.map(\.lastPathComponent), ["Draft.md", "draft (2).md", "Draft (2) (2).md"])
        let files = try batch.files.map { try String(contentsOf: $0, encoding: .utf8) }
        XCTAssertEqual(files, ["# Draft\n\nFirst body", "# draft\n\nSecond body", "# Draft \\(2\\)\n\nThird body"])
        batch.removeFiles()
        XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath: directory.path).isEmpty)
    }

    func testMovingANoteBetweenFoldersPreservesIdentityAndOtherRecords() throws {
        let attachment = NoteAttachment(kind: .drawing, fileName: "same.jpg")
        let note = Note(title: "Move me", body: "Text", isReadOnly: true, attachments: [attachment])
        let outside = Note(title: "Stay", body: "Same")
        let source = NoteFolder(name: "Source", notes: [note])
        let target = NoteFolder(name: "Target", notes: [])
        let archived = Note(title: "Legacy archive", body: "Same")
        let trash = DeletedNote(note: Note(title: "Trash", body: "Same"), deletedAt: Date())
        let initial = State(personalEntries: [.note(outside), .folder(source), .folder(target)], archivedNotes: [archived], recentlyDeleted: [trash])
        try JSONEncoder().encode(initial).write(to: stateURL)

        let store = NotesStore(documentsDirectory: directory)
        XCTAssertTrue(try store.move(noteID: note.id, into: target.id))
        let reloaded = NotesStore(documentsDirectory: directory)
        var expectedSource = source
        expectedSource.notes = []
        var expectedTarget = target
        expectedTarget.notes = [note]
        XCTAssertEqual(reloaded.personalEntries, [.note(outside), .folder(expectedSource), .folder(expectedTarget)])
        XCTAssertEqual(reloaded.archivedNotes, [archived])
        XCTAssertEqual(reloaded.recentlyDeleted, [trash])

        let saved = try Data(contentsOf: stateURL)
        XCTAssertFalse(try reloaded.move(noteID: note.id, into: target.id))
        XCTAssertFalse(try reloaded.move(noteID: note.id, into: UUID()))
        XCTAssertFalse(try reloaded.move(noteID: trash.id, into: target.id))
        XCTAssertEqual(try Data(contentsOf: stateURL), saved)
    }

    func testMovingLooseOrArchivedNotesDoesNotLeaveDuplicates() throws {
        let loose = Note(title: "Loose", body: "Text")
        let archived = Note(title: "Archived", body: "Other text")
        var folder = NoteFolder(name: "Target", notes: [])
        let initial = State(personalEntries: [.note(loose), .folder(folder)], archivedNotes: [archived], recentlyDeleted: [])
        try JSONEncoder().encode(initial).write(to: stateURL)
        let store = NotesStore(documentsDirectory: directory)
        XCTAssertTrue(try store.move(noteID: loose.id, into: folder.id))
        XCTAssertTrue(try store.move(noteID: archived.id, into: folder.id))
        folder.notes = [loose, archived]
        let reloaded = NotesStore(documentsDirectory: directory)
        XCTAssertEqual(reloaded.personalEntries, [.folder(folder)])
        XCTAssertTrue(reloaded.archivedNotes.isEmpty)
    }

    func testBatchMoveAndSoftDeletePreserveNotesAndAttachments() throws {
        let attachment = NoteAttachment(kind: .photo, fileName: "original.jpg")
        let loose = Note(title: "Loose", body: "A", attachments: [attachment])
        let archived = Note(title: "Archived", body: "B", isReadOnly: true)
        let kept = Note(title: "Stay", body: "C")
        var folder = NoteFolder(name: "Target", notes: [kept])
        let fixture = State(personalEntries: [.note(loose), .folder(folder)], archivedNotes: [archived], recentlyDeleted: [])
        try JSONEncoder().encode(fixture).write(to: stateURL)
        let attachments = directory.appendingPathComponent("Attachments")
        try FileManager.default.createDirectory(at: attachments, withIntermediateDirectories: false)
        let file = attachments.appendingPathComponent(attachment.fileName)
        let bytes = Data([1, 2, 3])
        try bytes.write(to: file)

        let store = NotesStore(documentsDirectory: directory)
        XCTAssertTrue(try store.move(noteIDs: [loose.id, archived.id, kept.id], into: folder.id))
        folder.notes = [kept, loose, archived]
        XCTAssertEqual(store.personalEntries, [.folder(folder)])
        XCTAssertTrue(store.archivedNotes.isEmpty)
        let deletionDate = Date(timeIntervalSinceReferenceDate: 10)
        try store.delete(noteIDs: [loose.id, archived.id], at: deletionDate)
        try store.delete(noteIDs: [loose.id], at: deletionDate)
        folder.notes = [kept]
        let reloaded = NotesStore(documentsDirectory: directory)
        XCTAssertEqual(reloaded.personalEntries, [.folder(folder)])
        XCTAssertEqual(reloaded.recentlyDeleted, [loose, archived].map { DeletedNote(note: $0, deletedAt: deletionDate) })
        try reloaded.restore(noteID: loose.id)
        XCTAssertEqual(reloaded.personalEntries, [.note(loose), .folder(folder)])
        XCTAssertEqual(reloaded.recentlyDeleted.map(\.note), [archived])
        XCTAssertEqual(try Data(contentsOf: file), bytes)
    }

    func testDeletingFolderPromotesItsNotesWithoutChangingThem() throws {
        let note = Note(title: "Keep me", body: "Original", isReadOnly: true,
                        attachments: [NoteAttachment(kind: .drawing, fileName: "original.jpg")])
        let folder = NoteFolder(name: "Remove me", notes: [note])
        let otherFolder = NoteFolder(name: "Keep folder", notes: [])
        let trash = DeletedNote(note: Note(title: "Trash", body: "Unchanged"), deletedAt: Date())
        let initial = State(personalEntries: [.folder(folder), .folder(otherFolder)], archivedNotes: [], recentlyDeleted: [trash])
        try JSONEncoder().encode(initial).write(to: stateURL)

        let store = NotesStore(documentsDirectory: directory)
        try store.deleteFolder(id: folder.id)
        let saved = NotesStore(documentsDirectory: directory)
        XCTAssertEqual(saved.personalEntries, [.note(note), .folder(otherFolder)])
        XCTAssertEqual(saved.recentlyDeleted, [trash])
        let data = try Data(contentsOf: stateURL)
        try saved.deleteFolder(id: note.id)
        XCTAssertEqual(try Data(contentsOf: stateURL), data)
    }

    func testPermanentDeletionOnlyRemovesTheRequestedTrashEntry() throws {
        let deleted = DeletedNote(note: Note(title: "Remove me", body: "Gone"), deletedAt: Date())
        let otherDeleted = DeletedNote(note: Note(title: "Keep me", body: "Trash"), deletedAt: Date())
        let active = Note(title: "Active", body: "Keep")
        let archive = Note(title: "Archive", body: "Keep")
        let initial = State(personalEntries: [.note(active)], archivedNotes: [archive], recentlyDeleted: [deleted, otherDeleted])
        try JSONEncoder().encode(initial).write(to: stateURL)

        let store = NotesStore(documentsDirectory: directory)
        try store.permanentlyDelete(noteID: active.id)
        try store.permanentlyDelete(noteID: deleted.id)
        try store.restore(noteID: deleted.id)
        let saved = NotesStore(documentsDirectory: directory)
        XCTAssertEqual(saved.personalEntries, [.note(active)])
        XCTAssertEqual(saved.archivedNotes, [archive])
        XCTAssertEqual(saved.recentlyDeleted, [otherDeleted])
    }

    private struct State: Codable {
        var personalEntries: [VaultEntry]
        var archivedNotes: [Note]
        var recentlyDeleted: [DeletedNote]
    }
}
