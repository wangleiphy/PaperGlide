import XCTest

final class ReaderTests: XCTestCase {
    // Inspect the rendered row because VoiceOver reports the name even when the dot is gray.
    private func containsRedPixels(_ row: XCUIElement) throws -> Bool {
        let image = try XCTUnwrap(row.screenshot().image.cgImage)
        let width = image.width, height = image.height
        let context = try XCTUnwrap(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                             bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                             bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue))
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        let bytes = try XCTUnwrap(context.data).assumingMemoryBound(to: UInt8.self)
        return stride(from: 0, to: width * height * 4, by: 4).contains { offset in
            bytes[offset] > 180 && bytes[offset + 1] < 130 && bytes[offset + 2] < 140
        }
    }

    func testJumpByFilenameFromFilteredLibrary() throws {
        let app = XCUIApplication()
        app.launchEnvironment["PAPERGLIDE_TEST_RUN"] = UUID().uuidString
        app.launchArguments = ["-fixture-papers", "-tag-fixture", "-librarySortOrder", "Filename"]
        app.launch()
        let librarySearch = app.searchFields["Filename search"]
        XCTAssertTrue(librarySearch.waitForExistence(timeout: 10))
        let legacyRed = app.tables.cells["Paper 4.pdf"]
        XCTAssertTrue(legacyRed.waitForExistence(timeout: 5))
        XCTAssertTrue(try containsRedPixels(legacyRed))
        XCTAssertFalse(try containsRedPixels(app.tables.cells["Paper 5.pdf"]))
        librarySearch.tap()
        librarySearch.typeText("Paper 1")
        app.cells.containing(.staticText, identifier: "Paper 1").firstMatch.tap()
        app.buttons["Jump to PDF"].tap()
        let table = app.tables["PDF jump list"]
        XCTAssertTrue(table.waitForExistence(timeout: 5))
        XCTAssertEqual(table.cells.count, 5)
        XCTAssertTrue(try containsRedPixels(table.cells["Paper 4.pdf"]))
        XCTAssertFalse(try containsRedPixels(table.cells["Paper 5.pdf"]))
        let search = app.searchFields["Jump filename search"]
        search.tap()
        search.typeText("PeR 5.PdF")
        let fifth = table.cells["Paper 5.pdf"]
        XCTAssertTrue(fifth.waitForExistence(timeout: 5))
        XCTAssertEqual(table.cells.count, 1)
        XCTAssertEqual(fifth.value as? String, "Tags: Gray, To read")
        XCTAssertEqual(fifth.label, "Paper 5")
        fifth.tap()
        XCTAssertTrue(app.navigationBars["Paper 5"].waitForExistence(timeout: 5))
        app.buttons["Jump to PDF"].tap()
        XCTAssertTrue(table.waitForExistence(timeout: 5))
        XCTAssertEqual(table.cells.count, 5)
        app.buttons["Open library"].tap()
        XCTAssertTrue(librarySearch.waitForExistence(timeout: 5))
    }

    func testDeleteFromListAndReader() throws {
        let app = XCUIApplication()
        app.launchEnvironment["PAPERGLIDE_TEST_RUN"] = UUID().uuidString
        app.launchArguments = ["-fixture-papers", "-librarySortOrder", "Filename"]
        app.launch()
        let rows = app.tables.cells
        let first = rows.containing(.staticText, identifier: "Paper 1").firstMatch
        let second = rows.containing(.staticText, identifier: "Paper 2").firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 10))
        first.swipeLeft()
        app.buttons["Delete"].firstMatch.tap()
        let listPrompt = app.alerts["Delete Paper 1.pdf?"]
        listPrompt.buttons["Cancel"].tap()
        XCTAssertTrue(first.exists)
        first.swipeLeft()
        app.buttons["Delete"].firstMatch.tap()
        listPrompt.buttons["Delete"].tap()
        XCTAssertTrue(first.waitForNonExistence(timeout: 10))
        XCTAssertTrue(second.exists)
        second.tap()
        let trash = app.buttons["Delete PDF"]
        func confirmDeletion(_ number: Int) {
            trash.tap()
            app.alerts["Delete Paper \(number).pdf?"].buttons["Delete"].tap()
        }
        trash.tap()
        app.alerts["Delete Paper 2.pdf?"].buttons["Cancel"].tap()
        XCTAssertTrue(app.navigationBars["Paper 2"].exists)
        confirmDeletion(2)
        XCTAssertTrue(app.navigationBars["Paper 3"].waitForExistence(timeout: 10))
        app.buttons["Jump to PDF"].tap()
        app.buttons["Open library"].tap()
        XCTAssertTrue(app.buttons["Choose folder"].waitForExistence(timeout: 10))
        app.tables.firstMatch.swipeDown()
        XCTAssertTrue(rows.containing(.staticText, identifier: "Paper 3").firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(first.exists)
        XCTAssertFalse(second.exists)
        XCTAssertEqual(rows.count, 3)
        rows.containing(.staticText, identifier: "Paper 4").firstMatch.tap()
        confirmDeletion(4)
        XCTAssertTrue(app.navigationBars["Paper 5"].waitForExistence(timeout: 10))
        confirmDeletion(5)
        XCTAssertTrue(app.navigationBars["Paper 3"].waitForExistence(timeout: 10))
        confirmDeletion(3)
        XCTAssertTrue(app.buttons["Choose folder"].waitForExistence(timeout: 10))
        XCTAssertEqual(rows.count, 0)
    }

    func testGesturesAndPersistentTag() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-fixture-papers", "-librarySortOrder", "Filename"]
        app.launch()
        let paper = app.cells["Paper 2.pdf"]
        XCTAssertTrue(paper.waitForExistence(timeout: 20))
        paper.tap()
        let remove = app.buttons["Remove red tag"]
        if remove.exists { remove.tap() }
        app.buttons["Add red tag"].tap()
        XCTAssertTrue(remove.exists)

        // Exercise actual touch gestures, including loading a previously unopened neighbor.
        let middle = app.coordinate(withNormalizedOffset: CGVector(dx: 0.55, dy: 0.55))
        func swipe(_ dx: CGFloat, _ dy: CGFloat) {
            middle.press(forDuration: 0.05, thenDragTo: middle.withOffset(CGVector(dx: dx, dy: dy)))
        }
        let ready = app.staticTexts["Opening Paper 2.pdf"]
        XCTAssertTrue(ready.waitForNonExistence(timeout: 15))
        swipe(0, -270)
        XCTAssertTrue(app.navigationBars["Paper 2"].exists)
        swipe(-320, 4)
        XCTAssertTrue(app.navigationBars["Paper 3"].waitForExistence(timeout: 5))
        swipe(320, 0)
        XCTAssertTrue(app.navigationBars["Paper 2"].waitForExistence(timeout: 5))
        XCTAssertTrue(remove.exists)
        app.terminate()
        app.launch()
        app.buttons["Show red-tagged papers"].tap()
        XCTAssertTrue(paper.waitForExistence(timeout: 10))
        XCTAssertFalse(app.cells.containing(.staticText, identifier: "Paper 3").firstMatch.exists)
        paper.tap()
        remove.tap()
        app.buttons["Jump to PDF"].tap()
        app.buttons["Open library"].tap()
        XCTAssertTrue(app.buttons["Show all papers"].waitForExistence(timeout: 5))
        XCTAssertFalse(paper.exists)
        app.buttons["Show all papers"].tap()
        XCTAssertTrue(paper.waitForExistence(timeout: 5))
    }

    func testSortSearchAndMarkPDF() throws {
        let app = XCUIApplication()
        app.launchEnvironment["PAPERGLIDE_TEST_RUN"] = UUID().uuidString
        app.launchArguments = ["-fixture-papers", "-ink-fixtures"]
        app.launch()
        let sort = app.buttons["Sort papers"]
        XCTAssertTrue(sort.waitForExistence(timeout: 10))
        sort.tap()
        app.buttons["Date modified · newest first"].tap()
        let rows = app.tables.cells
        XCTAssertTrue(rows.element(boundBy: 0).staticTexts["Paper 5"].waitForExistence(timeout: 5))
        rows.element(boundBy: 0).tap()
        XCTAssertFalse(app.buttons["Next paper"].exists)
        XCTAssertFalse(app.buttons["Previous paper"].exists)
        let middle = app.coordinate(withNormalizedOffset: CGVector(dx: 0.55, dy: 0.55))
        middle.press(forDuration: 0.05, thenDragTo: middle.withOffset(CGVector(dx: -320, dy: 0)))
        XCTAssertTrue(app.navigationBars["Paper 4"].waitForExistence(timeout: 5))
        app.buttons["Jump to PDF"].tap()
        app.buttons["Open library"].tap()
        sort.tap()
        app.buttons["Date modified · oldest first"].tap()
        XCTAssertTrue(rows.element(boundBy: 0).staticTexts["Paper 1"].waitForExistence(timeout: 5))
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("pEr 4")
        XCTAssertTrue(rows.element(boundBy: 0).staticTexts["Paper 4"].waitForExistence(timeout: 5))
        XCTAssertEqual(rows.count, 1)
        rows.element(boundBy: 0).tap()
        XCTAssertFalse(app.buttons["Mark PDF"].exists)
        XCTAssertFalse(app.buttons["Save"].exists)
        let pencil = app.buttons["Pencil"]
        XCTAssertTrue(pencil.waitForExistence(timeout: 5))
        let eraser = app.buttons["Stroke eraser"]
        eraser.tap()
        XCTAssertEqual(eraser.value as? String, "On")
        pencil.tap()
        XCTAssertEqual(eraser.value as? String, "Off")
        XCTAssertFalse(app.buttons["Fine"].exists)
        app.pinch(withScale: 2.8, velocity: 2)
        pencil.press(forDuration: 0.8)
        app.buttons["Medium"].tap()
        XCTAssertEqual(pencil.value as? String, "Medium")
        pencil.press(forDuration: 0.8)
        app.buttons["Fine"].tap()
        XCTAssertEqual(pencil.value as? String, "Fine")
        pencil.press(forDuration: 0.8)
        app.buttons["Draw with finger"].tap()
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.42, dy: 0.52))
        start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 120, dy: 60)))
        let undo = app.buttons["Undo last stroke"]
        XCTAssertTrue(undo.isEnabled)
        undo.tap()
        XCTAssertFalse(undo.isEnabled)
        start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 150, dy: -60)))
        eraser.tap()
        XCTAssertEqual(eraser.value as? String, "On")
        start.withOffset(CGVector(dx: 70, dy: -28)).tap()
        let undoErase = app.buttons["Undo erase"]
        XCTAssertTrue(undoErase.waitForExistence(timeout: 5))
        undoErase.tap()
        XCTAssertTrue(undo.isEnabled)
        eraser.tap()
        XCTAssertEqual(eraser.value as? String, "Off")
        let zoomed = XCTAttachment(screenshot: app.screenshot())
        zoomed.name = "Fine ink at reading zoom"
        zoomed.lifetime = .keepAlways
        add(zoomed)
        app.buttons["Jump to PDF"].tap()
        app.buttons["Open library"].tap()
        XCTAssertTrue(app.tables.firstMatch.waitForExistence(timeout: 10))
        app.terminate()
        app.launch()
        sort.tap()
        app.buttons["Date created · newest first"].tap()
        let reopened = app.cells.containing(.staticText, identifier: "Paper 4").firstMatch
        XCTAssertTrue(reopened.waitForExistence(timeout: 10))
        reopened.tap()
        pencil.press(forDuration: 0.8)
        app.buttons["Draw with finger"].tap()
        eraser.tap()
        start.withOffset(CGVector(dx: 70, dy: -28)).tap()
        XCTAssertTrue(undoErase.waitForExistence(timeout: 5), "The reopened PDF must contain erasable, saved ink.")
    }
}
