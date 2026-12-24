import SwiftUI
import UniformTypeIdentifiers

struct NoteExport: FileDocument {
    static let markdown = UTType(filenameExtension: "md", conformingTo: .plainText)
        ?? UTType(importedAs: "net.daringfireball.markdown", conformingTo: .plainText)
    static let readableContentTypes = [markdown]
    let text: String
    let filename: String

    init(title: String, body: String) {
        let heading = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let singleLine = heading.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        let markdownSyntax = "\\`*_{}[]()#+-.!|&<>~"
        let rendered = singleLine.map { markdownSyntax.contains($0) ? "\\\($0)" : String($0) }.joined()
        text = singleLine.isEmpty ? body : "# \(rendered)\n\n\(body)"

        let forbidden = CharacterSet.controlCharacters.union(CharacterSet(charactersIn: "/:\\"))
        let sanitized = heading.components(separatedBy: forbidden).joined(separator: "-")
        var bounded = ""
        var byteCount = 0
        for character in sanitized {
            byteCount += String(character).utf8.count
            guard byteCount <= 120 else { break }
            bounded.append(character)
        }
        let cleanName = bounded.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: ".")))
        filename = cleanName.isEmpty ? "Note" : cleanName
    }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents, let contents = String(data: data, encoding: .utf8) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        text = contents
        filename = "Note"
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: Data(text.utf8))
    }
}

struct MarkdownBatch: Identifiable {
    private let directory: URL
    var id: URL { directory }
    let files: [URL]

    init(notes: [Note], parentDirectory: URL = FileManager.default.temporaryDirectory) throws {
        let directory = parentDirectory.appendingPathComponent("noteeeee-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        var names: Set<String> = []
        var files: [URL] = []
        do {
            for note in notes {
                let export = NoteExport(title: note.title, body: note.body)
                var name = "\(export.filename).md"
                var suffix = 2
                while !names.insert(name.folding(options: [.caseInsensitive], locale: Locale(identifier: "en_US_POSIX"))).inserted {
                    name = "\(export.filename) (\(suffix)).md"
                    suffix += 1
                }
                let url = directory.appendingPathComponent(name)
                try Data(export.text.utf8).write(to: url, options: .atomic)
                files.append(url)
            }
        } catch {
            try? FileManager.default.removeItem(at: directory)
            throw error
        }
        self.directory = directory
        self.files = files
    }

    func removeFiles() {
        try? FileManager.default.removeItem(at: directory)
    }
}

struct MarkdownFilesPicker: UIViewControllerRepresentable {
    let files: [URL]
    let onFinish: (Bool) -> Void

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forExporting: files, asCopy: true)
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ picker: UIDocumentPickerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(onFinish: onFinish) }

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let onFinish: (Bool) -> Void
        init(onFinish: @escaping (Bool) -> Void) { self.onFinish = onFinish }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            onFinish(!urls.isEmpty)
        }

        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            onFinish(false)
        }
    }
}
