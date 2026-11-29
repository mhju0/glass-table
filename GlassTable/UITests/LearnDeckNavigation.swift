// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import XCTest

extension XCUIElement {
    /// The spoken value: for the deck, "Lesson 3 of 5, <title>, <status>, …".
    var deckValue: String { value as? String ?? "" }
}

extension XCUIApplication {
    /// Learn's lesson deck: one element whose value names the lesson it shows.
    var learnDeck: XCUIElement { descendants(matching: .any)["learn-deck"] }

    /// Opens the lesson the deck shows, which is the current lesson on arrival.
    func openDeckLesson(file: StaticString = #filePath, line: UInt = #line) {
        let deck = learnDeck
        XCTAssertTrue(deck.waitForExistence(timeout: 15), "Learn deck", file: file, line: line)
        for _ in 0..<4 where !deck.isHittable { swipeDown() }
        XCTAssertTrue(deck.isHittable, "Learn deck", file: file, line: line)
        deck.tap()
    }

    /// Opens a lesson from the course sheet, which the hand under the deck opens.
    func openCourseLesson(_ id: String, file: StaticString = #filePath, line: UInt = #line) {
        let hand = buttons["learn-hand"]
        XCTAssertTrue(hand.waitForExistence(timeout: 15), "Learn hand", file: file, line: line)
        for _ in 0..<6 where !hand.isHittable { swipeUp() }
        hand.tap()
        let lesson = buttons["course-lesson-\(id)"]
        XCTAssertTrue(lesson.waitForExistence(timeout: 10), id, file: file, line: line)
        let sheet = scrollViews["course-sheet"]
        for _ in 0..<12 where !lesson.isHittable {
            if lesson.frame.midY > sheet.frame.midY { sheet.swipeUp() } else { sheet.swipeDown() }
        }
        XCTAssertTrue(lesson.isHittable, id, file: file, line: line)
        lesson.tap()
    }

    /// The lesson review lives on the Progress tab.
    func openCourseReviewFromProgress(file: StaticString = #filePath, line: UInt = #line) {
        let tab = tabBars.buttons.element(boundBy: 2)
        XCTAssertTrue(tab.waitForExistence(timeout: 15), "Progress tab", file: file, line: line)
        tab.tap()
        let row = buttons["progress-course-review"]
        XCTAssertTrue(row.waitForExistence(timeout: 10), "Review lessons", file: file, line: line)
        for _ in 0..<6 where !row.isHittable { swipeUp() }
        XCTAssertTrue(row.isHittable, "Review lessons", file: file, line: line)
        row.tap()
    }
}
