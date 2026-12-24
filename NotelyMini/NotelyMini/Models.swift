import Foundation

struct NoteAttachment: Codable, Identifiable, Equatable {
    enum Kind: String, Codable { case photo, drawing }
    var id = UUID()
    var kind: Kind
    var fileName: String
}

struct Note: Codable, Identifiable, Equatable {
    var id = UUID()
    var title: String
    var body: String
    var isReadOnly: Bool = false
    var attachments: [NoteAttachment] = []
}

struct NoteFolder: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var notes: [Note]
}

enum VaultEntry: Codable, Identifiable, Equatable {
    case note(Note)
    case folder(NoteFolder)

    var id: UUID {
        switch self {
        case .note(let n): n.id
        case .folder(let f): f.id
        }
    }
}

struct DeletedNote: Codable, Identifiable, Equatable {
    var note: Note
    var deletedAt: Date
    var id: UUID { note.id }
}
