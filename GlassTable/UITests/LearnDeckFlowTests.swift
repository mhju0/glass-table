// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import XCTest

/// Learn's swipe deck (E3) and course sheet (E4): the deck opens on the current lesson,
/// later lessons stay locked, finished ones replay, and review moved to Progress.
final class LearnDeckFlowTests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    func testFreshLearnerDeckOpensOnTheFirstLessonAndKeepsLaterOnesLocked() {
        let app = launch()
        let deck = app.learnDeck
        XCTAssertTrue(deck.waitForExistence(timeout: 15))
        XCTAssertEqual(deck.label, "Lessons in this unit")
        XCTAssertEqual(deck.deckValue, "Lesson 1 of 5, Your cards and shared cards, Current lesson, 4 questions")
        let unit = app.descendants(matching: .any)["learn-unit-line"]
        XCTAssertEqual(unit.label, "Unit 1 · Follow a hand")
        XCTAssertEqual(unit.value as? String, "0 of 5 lessons done")
        let hand = app.buttons["learn-hand"]
        XCTAssertTrue(hand.exists)
        XCTAssertEqual(hand.value as? String, "0 of 5 done, current lesson 1")
        XCTAssertFalse(app.buttons["learn-course-review"].exists, "Review lessons left Learn")
        attach(app, "deck-fresh-en-light")

        deck.swipeLeft()
        XCTAssertTrue(waitForValue(deck, prefix: "Lesson 2 of 5, Rank and suit, Locked"), deck.deckValue)
        attach(app, "deck-fresh-locked-peek-en-light")
        deck.tap()
        XCTAssertFalse(app.buttons["unit-a-close"].waitForExistence(timeout: 2), "A locked lesson does not open")

        // Learn always comes back to the current lesson.
        app.tabBars.buttons.element(boundBy: 1).tap()
        app.tabBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(waitForValue(deck, prefix: "Lesson 1 of 5"), deck.deckValue)
        app.openDeckLesson()
        XCTAssertTrue(app.buttons["unit-a-close"].waitForExistence(timeout: 10))
    }

    func testMidUnitDeckOpensOnTheSavedLessonAndFinishedLessonsReplay() {
        let app = launch(at: "a3")
        let deck = app.learnDeck
        XCTAssertTrue(deck.waitForExistence(timeout: 15))
        XCTAssertEqual(deck.deckValue, "Lesson 3 of 5, Find a pair, Current lesson, 4 questions")
        XCTAssertEqual(app.buttons["learn-hand"].value as? String, "2 of 5 done, current lesson 3")
        attach(app, "deck-mid-unit-en-light")

        deck.swipeRight()
        XCTAssertTrue(waitForValue(deck, prefix: "Lesson 2 of 5, Rank and suit, Done"), deck.deckValue)
        attach(app, "deck-mid-unit-done-en-light")
        deck.tap()
        XCTAssertTrue(app.buttons["course-review-close"].waitForExistence(timeout: 10), "A finished lesson replays")
        XCTAssertEqual(app.staticTexts["course-review-scope"].label, "Rank and suit")
        app.buttons["course-review-close"].tap()
        // Back from a replay the deck stays put; it returns to the current lesson when
        // Learn appears again.
        XCTAssertTrue(waitForValue(deck, prefix: "Lesson 2 of 5"), deck.deckValue)
        app.tabBars.buttons.element(boundBy: 1).tap()
        app.tabBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(waitForValue(deck, prefix: "Lesson 3 of 5"), deck.deckValue)
    }

    func testCourseSheetOpensDoneAndCurrentLessonsOnly() {
        let app = launch(at: "a3")
        let hand = app.buttons["learn-hand"]
        XCTAssertTrue(hand.waitForExistence(timeout: 15))
        hand.tap()
        XCTAssertTrue(app.staticTexts["course-sheet-title"].waitForExistence(timeout: 10))
        attach(app, "course-sheet-en-light")
        XCTAssertTrue(app.buttons["course-lesson-a1"].exists, "Done lessons open")
        XCTAssertTrue(app.buttons["course-lesson-a3"].exists, "The current lesson opens")
        for locked in ["a4", "a5", "b1", "c1"] {
            XCTAssertTrue(app.descendants(matching: .any)["course-lesson-\(locked)"].exists, locked)
            XCTAssertFalse(app.buttons["course-lesson-\(locked)"].exists, "\(locked) is locked")
        }
        let current = app.buttons["course-lesson-a3"]
        XCTAssertEqual(current.label, "Lesson 3 of 5, Find a pair")
        XCTAssertEqual(current.value as? String, "Current lesson")
        XCTAssertEqual(app.descendants(matching: .any)["course-lesson-b1"].value as? String, "Locked")
        current.tap()
        XCTAssertTrue(app.buttons["unit-a-close"].waitForExistence(timeout: 10))
    }

    func testCompletedPathShowsTheLastUnitAllDone() {
        let app = launch(at: "complete")
        XCTAssertTrue(app.descendants(matching: .any)["learn-journey-complete"].waitForExistence(timeout: 15))
        let deck = app.learnDeck
        XCTAssertTrue(deck.deckValue.contains(", Done, "), deck.deckValue)
        XCTAssertTrue((app.buttons["learn-hand"].value as? String ?? "").hasPrefix("11 of 11 done"))
        attach(app, "deck-complete-en-light")
        app.buttons["learn-hand"].tap()
        XCTAssertTrue(app.staticTexts["course-sheet-title"].waitForExistence(timeout: 10))
        attach(app, "course-sheet-complete-en-light")
    }

    func testUnitFinishedMovesTheDeckToTheNextUnit() {
        let app = launch(at: "b1")
        let deck = app.learnDeck
        XCTAssertTrue(deck.waitForExistence(timeout: 15))
        XCTAssertTrue(deck.deckValue.hasPrefix("Lesson 1 of 13, "), deck.deckValue)
        XCTAssertEqual(app.descendants(matching: .any)["learn-unit-line"].label, "Unit 2 · Decide who wins")
        attach(app, "deck-unit-complete-en-light")
    }

    func testReviewLessonsOpensFromProgress() {
        let app = launch(at: "a3")
        app.openCourseReviewFromProgress()
        XCTAssertTrue(app.scrollViews["course-review-hub"].waitForExistence(timeout: 10))
    }

    func testKoreanAX5DeckReachesItsOpenButton() {
        let app = launch(at: "a3", language: "ko", accessible: true)
        let deck = app.learnDeck
        XCTAssertTrue(deck.waitForExistence(timeout: 15))
        XCTAssertEqual(deck.deckValue, "레슨 3 / 5, 페어 찾기, 지금 할 레슨, 문제 4개")
        attach(app, "deck-mid-unit-ko-dark-ax5")
        let tabBar = app.tabBars.firstMatch
        XCTAssertTrue(tabBar.exists)
        XCTAssertGreaterThan(tabBar.frame.minY - deck.frame.minY, 100, "The lesson card is visible")
        deck.swipeLeft()
        XCTAssertTrue(waitForValue(deck, prefix: "레슨 4 / 5"), deck.deckValue)
        deck.swipeRight()
        XCTAssertTrue(waitForValue(deck, prefix: "레슨 3 / 5"), deck.deckValue)
        // The card's button fills its face, so open it from the portion above the tab bar.
        let visibleHeight = min(deck.frame.height, tabBar.frame.minY - deck.frame.minY)
        deck.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: visibleHeight / deck.frame.height / 2)).tap()
        let close = app.buttons["unit-a-close"]
        XCTAssertTrue(close.waitForExistence(timeout: 10))
        close.tap()
        app.swipeUp()
        attach(app, "deck-mid-unit-ko-dark-ax5-hand")
        let hand = app.buttons["learn-hand"]
        for _ in 0..<4 where !hand.isHittable { app.swipeUp() }
        XCTAssertTrue(hand.isHittable)
        hand.tap()
        XCTAssertTrue(app.staticTexts["course-sheet-title"].waitForExistence(timeout: 10))
        attach(app, "course-sheet-ko-dark-ax5")
    }

    // MARK: Helpers

    private func launch(at lesson: String? = nil, language: String = "en", accessible: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment = ["GT_TEST_STORE_ID": UUID().uuidString, "GT_TEST_FIRST_LESSON": "0",
                                 "GT_TEST_FIRST_PLACEMENT": "0", "GT_DEMO_LANGUAGE": language, "GT_DEMO_TAB": "learn"]
        if let lesson { app.launchEnvironment["GT_DEMO_LEARN_AT"] = lesson }
        app.launchArguments = ["-appAppearance", language == "en" ? "light" : "dark",
                               "-UIPreferredContentSizeCategoryName",
                               accessible ? "UICTContentSizeCategoryAccessibilityXXXL" : "UICTContentSizeCategoryL"]
        app.launch()
        return app
    }

    private func waitForValue(_ element: XCUIElement, prefix: String) -> Bool {
        let predicate = NSPredicate(format: "value BEGINSWITH %@", prefix)
        return XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: predicate, object: element)],
                                timeout: 5) == .completed
    }

    private func attach(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
