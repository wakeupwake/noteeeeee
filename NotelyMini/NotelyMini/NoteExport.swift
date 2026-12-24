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
