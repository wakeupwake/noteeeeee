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

    func testHomeUsesBrandAndKeepsRecentlyDeletedVisible() {
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.staticTexts["noteeeee"].waitForExistence(timeout: 5))
        let trash = app.buttons["recently-deleted"]
        for _ in 0..<12 where !trash.isHittable { app.swipeUp() }
        XCTAssertTrue(trash.isHittable)
        trash.tap()
        XCTAssertTrue(app.navigationBars["Recently Deleted"].waitForExistence(timeout: 5))
    }

    func testSelectTwoNotesAndExportThemTogether() {
        let app = XCUIApplication()
        app.launch()
        let suffix = String(UUID().uuidString.prefix(8))
        let first = "Batch A \(suffix)"
        let second = "Batch B \(suffix)"
        writeNote(first, body: "First batch body", in: app)
        writeNote(second, body: "Second batch body", in: app)

        XCTAssertFalse(app.buttons["select-notes"].exists)
        let firstRow = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", first)).firstMatch
        let secondRow = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", second)).firstMatch
        firstRow.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.5)).press(forDuration: 0.6)
        let export = app.buttons["bulk-export"]
        XCTAssertTrue(export.waitForExistence(timeout: 5), "Hold the right half to start selecting")
        XCTAssertTrue(firstRow.isSelected)
        secondRow.tap()
        XCTAssertTrue(secondRow.isSelected)
        XCTAssertTrue(export.isEnabled)
        export.tap()

        let save = app.buttons["Save"].firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: 12), "One Files picker should export both selected notes")
        XCTAssertTrue(save.isEnabled)
        save.tap()
        XCTAssertTrue(app.buttons["new-note"].waitForExistence(timeout: 10))
        XCTAssertFalse(export.exists)
    }

    func testHoldRightThenDeleteMovesNoteToRecentlyDeleted() {
        let app = XCUIApplication()
        app.launch()
        let title = "Delete \(UUID().uuidString.prefix(8))"
        writeNote(title, body: "Keep me recoverable", in: app)
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
        row.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.5)).press(forDuration: 0.6)
        let trash = app.buttons["bulk-delete"]
        XCTAssertTrue(trash.waitForExistence(timeout: 4))
        XCTAssertLessThan(trash.frame.midX, app.buttons["bulk-export"].frame.midX)
        trash.tap()
        app.buttons["Move to Recently Deleted"].tap()
        XCTAssertFalse(row.exists)
        let recentlyDeleted = app.buttons["recently-deleted"]
        for _ in 0..<12 where !recentlyDeleted.isHittable { app.swipeUp() }
        recentlyDeleted.tap()
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()
        app.buttons["restore-note"].tap()
        XCTAssertFalse(row.exists)
    }

    func testPermanentlyDeletingFromTrashRequiresConfirmation() {
        let app = XCUIApplication()
        app.launch()
        let title = "Purge \(UUID().uuidString.prefix(8))"
        writeNote(title, body: "Test only", in: app)
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
        row.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.5)).press(forDuration: 0.6)
        app.buttons["bulk-delete"].tap()
        app.buttons["Move to Recently Deleted"].tap()
        let trash = app.buttons["recently-deleted"]
        for _ in 0..<12 where !trash.isHittable { app.swipeUp() }
        XCTAssertTrue(trash.isHittable)
        trash.tap()
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()

        let delete = app.buttons["permanent-delete"]
        delete.tap()
        app.buttons["Cancel"].tap()
        XCTAssertTrue(delete.isHittable)
        delete.tap()
        let confirm = app.buttons.matching(NSPredicate(format: "label == %@ AND identifier != %@", "Delete Permanently", "permanent-delete")).firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()
        XCTAssertTrue(delete.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.navigationBars["Recently Deleted"].exists)
        XCTAssertFalse(row.exists)
    }

    func testTrashToolbarDeletesOnlySelectionThenClearsTrash() throws {
        #if !targetEnvironment(simulator)
        throw XCTSkip("Delete All must only run on a simulator with test data.")
        #endif
        let app = XCUIApplication()
        app.launch()
        let suffix = UUID().uuidString.prefix(8)
        let first = "Trash A \(suffix)"
        let second = "Trash B \(suffix)"
        let link = app.buttons["recently-deleted"]
        for _ in 0..<12 where !link.isHittable { app.swipeUp() }
        XCTAssertTrue(link.isHittable)
        link.tap()
        XCTAssertTrue(app.navigationBars["Recently Deleted"].waitForExistence(timeout: 5))
        try XCTSkipUnless(app.staticTexts["Nothing recently deleted"].exists,
                          "Delete All must not run with pre-existing notes in the trash.")
        app.navigationBars["Recently Deleted"].buttons.firstMatch.tap()
        writeNote(first, body: "Delete this one first", in: app)
        writeNote(second, body: "Keep until Delete All", in: app)
        let firstRow = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", first)).firstMatch
        let secondRow = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", second)).firstMatch
        secondRow.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.5)).press(forDuration: 0.6)
        firstRow.tap()
        app.buttons["bulk-delete"].tap()
        app.buttons["Move to Recently Deleted"].tap()
        for _ in 0..<12 where !link.isHittable { app.swipeUp() }
        link.tap()

        let trash = app.buttons["trash-delete"]
        XCTAssertTrue(trash.waitForExistence(timeout: 5), "Trash must be visible from the list")
        XCTAssertTrue(trash.isEnabled)
        firstRow.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.5)).press(forDuration: 0.6)
        XCTAssertTrue(firstRow.isSelected)
        secondRow.tap()
        XCTAssertTrue(secondRow.isSelected)
        secondRow.tap()
        XCTAssertFalse(secondRow.isSelected)
        trash.tap()
        let alert = app.alerts.firstMatch
        alert.buttons["Cancel"].tap()
        XCTAssertTrue(firstRow.isSelected)
        trash.tap()
        alert.buttons["Delete Selected"].tap()
        XCTAssertTrue(firstRow.waitForNonExistence(timeout: 5))
        XCTAssertTrue(secondRow.exists)
        XCTAssertFalse(secondRow.isSelected)
        XCTAssertEqual(app.scrollViews.firstMatch.buttons.count, 1, "Delete All must only affect the remaining test note")
        trash.tap()
        alert.buttons["Delete All"].tap()
        XCTAssertTrue(secondRow.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Nothing recently deleted"].exists)
        XCTAssertFalse(trash.isEnabled)
    }

    private func writeNote(_ title: String, body: String, in app: XCUIApplication) {
        openNewNote(in: app)
        app.textFields["note-title"].tap()
        app.textFields["note-title"].typeText(title)
        app.textViews["note-body"].tap()
        app.textViews["note-body"].typeText(body)
        app.buttons["note-done"].tap()
    }

    private func openNewNote(in app: XCUIApplication) {
        let newNote = app.buttons["new-note"]
        XCTAssertTrue(newNote.waitForExistence(timeout: 5), "Notes should be the launch screen, with a direct New Note button")
        newNote.tap()
    }
}
