# noteeeeee

An iPhone notebook for writing and exporting Markdown. Open the app to see your notes, tap **+** to write, and tap **Done** to save. The export button saves a single note as a UTF-8 `.md` file in Files, including to a folder used by Obsidian. You can export a draft before saving it in the app.

The app keeps the existing notes file, folders, archive and recently deleted notes. It no longer creates, displays or removes drawings and photo attachments. Existing attachment files are left in place; Markdown export includes text only.

Open `NotelyMini/NotelyMini.xcodeproj` in Xcode and run the `NotelyMini` scheme on an iOS 17 or later device or simulator. The same scheme runs the unit and UI tests. If you change targets or source filenames, regenerate the project with `xcodegen generate` in `NotelyMini/`.
