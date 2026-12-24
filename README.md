# noteeeee

An iPhone notebook for writing and exporting Markdown. Tap **+** to write, **Done** to save, or the export button in a note to save a UTF-8 `.md` file in Files. To export several notes at once, tap **Select** in the list, choose your notes, then use **Export**. Each note becomes a separate file.

Folders can collapse. Previously archived notes appear in the main list; **Recently Deleted** is still separate. The existing note records and attachment files are left in place. Markdown export includes text only.

Open `NotelyMini/NotelyMini.xcodeproj` in Xcode and run the `NotelyMini` scheme on an iOS 17 or later device or simulator. The same scheme runs the unit and UI tests. If you change targets or source filenames, regenerate the project with `xcodegen generate` in `NotelyMini/`.
