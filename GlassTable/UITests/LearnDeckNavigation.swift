// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import XCTest

extension XCUIElement {
    /// The spoken value: for the deck, "Lesson 3 of 5, <title>, <status>, …".
    var deckValue: String { value as? String ?? "" }
}

extension XCUIApplication {
    /// Learn's current lesson card.
    var learnDeck: XCUIElement { descendants(matching: .any)["learn-deck"] }

    /// Opens the lesson the deck shows, which is the current lesson on arrival.
    func openDeckLesson(file: StaticString = #filePath, line: UInt = #line) {
        let deck = learnDeck
        XCTAssertTrue(deck.waitForExistence(timeout: 15), "Learn deck", file: file, line: line)
        for _ in 0..<4 where !deck.isHittable { swipeDown() }
        XCTAssertTrue(deck.isHittable, "Learn deck", file: file, line: line)
        deck.tap()
    }

    /// Opens a lesson from the course sheet.
    func openCourseLesson(_ id: String, file: StaticString = #filePath, line: UInt = #line) {
        let course = buttons["learn-view-course"]
        reveal(course, "View course", file: file, line: line)
        course.tap()
        let lesson = buttons["course-lesson-\(id)"]
        XCTAssertTrue(lesson.waitForExistence(timeout: 10), id, file: file, line: line)
        let sheet = scrollViews["course-sheet"]
        for _ in 0..<12 where !lesson.isHittable {
            if lesson.frame.midY > sheet.frame.midY { sheet.swipeUp() } else { sheet.swipeDown() }
        }
        XCTAssertTrue(lesson.isHittable, id, file: file, line: line)
        lesson.tap()
    }

    /// Scrolls the current screen until `element` can be tapped.
    func reveal(_ element: XCUIElement, _ name: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: 15), name, file: file, line: line)
        for _ in 0..<10 where !element.isHittable {
            if element.frame.minY > frame.midY { swipeUp() } else { swipeDown() }
        }
        XCTAssertTrue(element.isHittable, name, file: file, line: line)
    }

    /// Progress opens from the Learn tab (D68).
    func openProgress(file: StaticString = #filePath, line: UInt = #line) {
        let tab = tabBars.buttons.element(boundBy: 0)
        XCTAssertTrue(tab.waitForExistence(timeout: 15), "Learn tab", file: file, line: line)
        tab.tap()
        let row = buttons["learn-progress"]
        reveal(row, "My progress", file: file, line: line)
        row.tap()
        XCTAssertTrue(descendants(matching: .any)["progress-page"].waitForExistence(timeout: 10),
                      "Progress page", file: file, line: line)
    }

    /// The detailed activity history sits one level under Progress.
    func openActivity(file: StaticString = #filePath, line: UInt = #line) {
        openProgress(file: file, line: line)
        let segment = buttons["records-segment-skills"]
        reveal(segment, "Skills segment", file: file, line: line)
        segment.tap()
    }

    /// Records' three segments: progress, skills, answers.
    func openRecordsSegment(_ name: String, file: StaticString = #filePath, line: UInt = #line) {
        let segment = buttons["records-segment-\(name)"]
        reveal(segment, "\(name) segment", file: file, line: line)
        segment.tap()
    }

    /// 선택 공부, the page behind Learn's third entrance (D70).
    func openStudy(file: StaticString = #filePath, line: UInt = #line) {
        if descendants(matching: .any)["study-page"].exists { return }
        let entrance = buttons["learn-study"]
        reveal(entrance, "Extra study", file: file, line: line)
        entrance.waitForStableFrame()
        XCTAssertTrue(entrance.isHittable, "Extra study after scrolling", file: file, line: line)
        entrance.tap()
        XCTAssertTrue(descendants(matching: .any)["study-page"].waitForExistence(timeout: 10),
                      "Study page", file: file, line: line)
    }

    /// Browse reviews, reached through Progress.
    func openCourseReviewFromProgress(file: StaticString = #filePath, line: UInt = #line) {
        openProgress(file: file, line: line)
        let row = buttons["progress-course-review"]
        reveal(row, "Review lessons", file: file, line: line)
        row.tap()
    }
}
