import XCTest

final class WritingTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testCreateEditAndReadNoteAfterRelaunch() {
        let app = XCUIApplication()
        app.launch()
        let title = "Writing \(UUID().uuidString.prefix(8))"
        openNewNote(in: app)
        app.textFields["note-title"].tap()
        app.textFields["note-title"].typeText(title)
        app.textViews["note-body"].tap()
        app.textViews["note-body"].typeText("First draft")
        app.buttons["note-done"].tap()

        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()
        let editor = app.textViews["note-body"]
        XCTAssertEqual(editor.value as? String, "First draft")
        editor.tap()
        editor.typeText(" revised")
        let edited = editor.value as? String
        XCTAssertTrue(edited?.contains("First draft") == true)
        XCTAssertTrue(edited?.contains("revised") == true)
        app.buttons["note-done"].tap()
        app.terminate()
        app.launch()

        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()
        XCTAssertEqual(editor.value as? String, edited)
        XCTAssertTrue(app.buttons["note-export"].isEnabled)
        XCTAssertFalse(app.buttons["scribble"].exists)
        XCTAssertFalse(app.buttons["photo"].exists)
    }

    func testExportUnsavedDraftAsFile() {
        let app = XCUIApplication()
        app.launch()
        openNewNote(in: app)
        let title = "Export \(UUID().uuidString.prefix(8))"
        app.textFields["note-title"].tap()
        app.textFields["note-title"].typeText(title)
        app.textViews["note-body"].tap()
        app.textViews["note-body"].typeText("Export this draft")
        app.buttons["note-export"].tap()

        let save = app.buttons["Save"].firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: 10), "The system file export sheet should open")
        XCTAssertTrue(app.textFields.containing(NSPredicate(format: "value BEGINSWITH %@", title)).firstMatch.exists)
        XCTAssertTrue(save.isEnabled)
        save.tap()
        let editor = app.textViews["note-body"]
        XCTAssertTrue(editor.waitForExistence(timeout: 8))
        XCTAssertEqual(editor.value as? String, "Export this draft")
    }

    private func openNewNote(in app: XCUIApplication) {
        let newNote = app.buttons["new-note"]
        XCTAssertTrue(newNote.waitForExistence(timeout: 5), "Notes should be the launch screen, with a direct New Note button")
        newNote.tap()
    }
}
