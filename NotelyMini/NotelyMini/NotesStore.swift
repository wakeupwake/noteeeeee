import Foundation
import Observation

@Observable
final class NotesStore {
    var personalEntries: [VaultEntry] { state.personalEntries }
    var archivedNotes: [Note] { state.archivedNotes }
    var recentlyDeleted: [DeletedNote] { state.recentlyDeleted }
    private(set) var loadError: Error?

    private let fileURL: URL
    private var state = State()

    private struct State: Codable {
        var personalEntries: [VaultEntry] = []
        var archivedNotes: [Note] = []
        var recentlyDeleted: [DeletedNote] = []
    }

    init(documentsDirectory: URL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]) {
        fileURL = documentsDirectory.appendingPathComponent("notely-mini.json")
        do {
            let data = try Data(contentsOf: fileURL)
            let decoder = JSONDecoder()
            if let current = try? decoder.decode(State.self, from: data) {
                state = current
            } else {
                state.personalEntries = try decoder.decode([VaultEntry].self, from: data)
            }
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            // A new installation starts empty; reading never writes to the container.
        } catch {
            loadError = error
        }
    }

    func save(title: String, body: String, for id: UUID? = nil) throws {
        if let loadError { throw loadError }
        var next = state
        if let id {
            if let index = next.personalEntries.firstIndex(where: { $0.id == id }),
               case .note(let note) = next.personalEntries[index] {
                next.personalEntries[index] = .note(try edited(note, title: title, body: body))
            } else if let index = next.personalEntries.firstIndex(where: {
                if case .folder(let folder) = $0 { return folder.notes.contains { $0.id == id } }
                return false
            }), case .folder(var folder) = next.personalEntries[index],
                let noteIndex = folder.notes.firstIndex(where: { $0.id == id }) {
                folder.notes[noteIndex] = try edited(folder.notes[noteIndex], title: title, body: body)
                next.personalEntries[index] = .folder(folder)
            } else if let index = next.archivedNotes.firstIndex(where: { $0.id == id }) {
                next.archivedNotes[index] = try edited(next.archivedNotes[index], title: title, body: body)
            } else {
                throw EditError.noteUnavailable
            }
        } else {
            next.personalEntries.insert(.note(Note(title: title, body: body)), at: 0)
        }
        try persist(next)
    }

    @discardableResult
    func move(noteID: UUID, into folderID: UUID) throws -> Bool {
        if let loadError { throw loadError }
        var next = state
        guard let targetIndex = next.personalEntries.firstIndex(where: { $0.id == folderID }),
              case .folder(var target) = next.personalEntries[targetIndex],
              !target.notes.contains(where: { $0.id == noteID }) else { return false }

        let note: Note
        if let index = next.personalEntries.firstIndex(where: { $0.id == noteID }),
           case .note(let loose) = next.personalEntries[index] {
            note = loose
            next.personalEntries.remove(at: index)
        } else if let index = next.personalEntries.firstIndex(where: { entry in
            if case .folder(let folder) = entry { return folder.notes.contains { $0.id == noteID } }
            return false
        }), case .folder(var source) = next.personalEntries[index],
            let noteIndex = source.notes.firstIndex(where: { $0.id == noteID }) {
            note = source.notes.remove(at: noteIndex)
            next.personalEntries[index] = .folder(source)
        } else if let index = next.archivedNotes.firstIndex(where: { $0.id == noteID }) {
            note = next.archivedNotes.remove(at: index)
        } else {
            return false
        }
        guard let updatedTargetIndex = next.personalEntries.firstIndex(where: { $0.id == folderID }) else { return false }
        target.notes.append(note)
        next.personalEntries[updatedTargetIndex] = .folder(target)
        try persist(next)
        return true
    }

    private func persist(_ next: State) throws {
        try JSONEncoder().encode(next).write(to: fileURL, options: .atomic)
        state = next
    }

    private func edited(_ note: Note, title: String, body: String) throws -> Note {
        guard !note.isReadOnly else { throw EditError.noteUnavailable }
        var copy = note
        copy.title = title
        copy.body = body
        return copy
    }

    private enum EditError: LocalizedError {
        case noteUnavailable

        var errorDescription: String? { "This note can't be edited." }
    }
}
