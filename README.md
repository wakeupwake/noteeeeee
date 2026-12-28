# noteeeee

An iPhone notebook for writing and exporting Markdown. Tap **+** to write, **Done** to save, or the export button in a note to save a UTF-8 `.md` file in Files. Hold the right half of a note to select it and tap other notes to add them. Export saves one `.md` per note. The trash button moves the selection to **Recently Deleted**, where a note can be restored to the main list. To move one note or the whole selection into a folder, hold the left half of a selected note and drag it onto the folder. Pull down to refresh the list.

Folders expand and collapse. To remove a folder, hold its title and choose **Delete Folder**. Its notes move to the main list without being deleted. Previously archived notes also appear in the main list. In **Recently Deleted**, use the trash button to delete all notes, or hold the right half of a row and tap other rows to delete just the selection. Both actions require confirmation. Open a note to restore it or delete it individually. Existing attachment files are left in place. Markdown export includes text only.

Open `NotelyMini/NotelyMini.xcodeproj` in Xcode and run the `NotelyMini` scheme on an iOS 17 or later device or simulator. The same scheme runs the unit and UI tests. If you change targets or source filenames, regenerate the project with `xcodegen generate` in `NotelyMini/`.
