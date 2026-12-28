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
        try move(noteIDs: [noteID], into: folderID)
    }

    @discardableResult
    func move(noteIDs: Set<UUID>, into folderID: UUID) throws -> Bool {
        if let loadError { throw loadError }
        var next = state
        guard let entry = next.personalEntries.first(where: { $0.id == folderID }),
              case .folder(var target) = entry else { return false }
        let moving = extract(noteIDs.subtracting(target.notes.map(\.id)), from: &next)
        guard !moving.isEmpty, let targetIndex = next.personalEntries.firstIndex(where: { $0.id == folderID }) else { return false }
        target.notes.append(contentsOf: moving)
        next.personalEntries[targetIndex] = .folder(target)
        try persist(next)
        return true
    }

    func delete(noteIDs: Set<UUID>, at date: Date = Date()) throws {
        if let loadError { throw loadError }
        var next = state
        let notes = extract(noteIDs, from: &next)
        guard !notes.isEmpty else { return }
        next.recentlyDeleted.insert(contentsOf: notes.map { DeletedNote(note: $0, deletedAt: date) }, at: 0)
        try persist(next)
    }

    func restore(noteID: UUID) throws {
        if let loadError { throw loadError }
        var next = state
        guard let index = next.recentlyDeleted.firstIndex(where: { $0.id == noteID }) else { return }
        let entry = next.recentlyDeleted.remove(at: index)
        next.personalEntries.insert(.note(entry.note), at: 0)
        try persist(next)
    }

    func deleteFolder(id: UUID) throws {
        if let loadError { throw loadError }
        var next = state
        guard let index = next.personalEntries.firstIndex(where: { $0.id == id }),
              case .folder(let folder) = next.personalEntries[index] else { return }
        next.personalEntries.replaceSubrange(index...index, with: folder.notes.map(VaultEntry.note))
        try persist(next)
    }

    func permanentlyDelete(noteID: UUID) throws {
        try permanentlyDelete(noteIDs: [noteID])
    }

    func permanentlyDelete(noteIDs: Set<UUID>) throws {
        if let loadError { throw loadError }
        var next = state
        next.recentlyDeleted.removeAll { noteIDs.contains($0.id) }
        guard next.recentlyDeleted.count != state.recentlyDeleted.count else { return }
        try persist(next)
    }

    private func extract(_ ids: Set<UUID>, from snapshot: inout State) -> [Note] {
        var extracted: [Note] = []
        func take(_ note: Note) -> Bool {
            guard ids.contains(note.id) else { return false }
            extracted.append(note)
            return true
        }
        snapshot.personalEntries = snapshot.personalEntries.compactMap { entry in
            switch entry {
            case .note(let note): return take(note) ? nil : entry
            case .folder(var folder):
                folder.notes.removeAll(where: take)
                return .folder(folder)
            }
        }
        snapshot.archivedNotes.removeAll(where: take)
        return extracted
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
