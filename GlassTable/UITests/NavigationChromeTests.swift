import XCTest

final class NavigationChromeTests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    func testEnglishLightNavigationControls() { exercise(korean: false, accessibility: false) }
    func testKoreanDarkAXNavigationControls() { exercise(korean: true, accessibility: true) }

    /// Rows pass through the room above the tab bar while a page scrolls, and they take
    /// taps there. On iOS 17 they take none while that room is an inset of the scroll view.
    func testRowJustAboveTheTabBarTakesATap() {
        let app = launch(["GT_DEMO_SETTINGS": "1"], korean: false, accessibility: false)
        let row = app.buttons["settings-backup"]
        app.reveal(row, "Backup and restore")
        let middle = CGVector(dx: 0.5, dy: 0.5)
        let target = app.tabBars.firstMatch.frame.minY - 50
        let start = row.coordinate(withNormalizedOffset: middle)
        start.press(forDuration: 0.05,
                    thenDragTo: start.withOffset(CGVector(dx: 0, dy: target - row.frame.midY)),
                    withVelocity: .slow, thenHoldForDuration: 0.2)
        row.waitForStableFrame()
        XCTAssertEqual(row.frame.midY, target, accuracy: 40, "The row stands just above the bar")
        row.coordinate(withNormalizedOffset: middle).tap()
        XCTAssertTrue(app.buttons["Back to Settings"].waitForExistence(timeout: 5))
    }

    /// The button beside the edge once stayed pressed during the swipe, and the answer counted.
    func testSwipeBackBesideAnAnswerGivesNoAnswer() {
        let app = XCUIApplication()
        app.launchArguments = ["-glassTable.language", "english"]
        // Without GT_DEMO_SEED, which would start the second launch without what the first one saved.
        app.launchEnvironment = ["GT_TEST_STORE_ID": UUID().uuidString, "GT_TEST_FIRST_LESSON": "0",
                                 "GT_DEMO_NODE": "u2-callFold"]
        app.launch()
        let fold = app.buttons["callfold-fold"]
        XCTAssertTrue(fold.waitForExistence(timeout: 15))
        fold.waitForStableFrame()
        let edge = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: 10, dy: fold.frame.midY))
        edge.slowDrag(by: CGVector(dx: 130, dy: 0))
        XCTAssertTrue(fold.waitForNonExistence(timeout: 5), "The swipe goes back")
        app.terminate()
        app.launch()
        XCTAssertTrue(fold.waitForExistence(timeout: 15), "The question is still open")
        XCTAssertFalse(app.buttons["reveal-sheet-toggle"].exists)
    }

    /// From iOS 18 on, a scroll in a sheet leaves the button it started on pressed, unless
    /// something takes the touch away. The course opened a lesson when it was scrolled.
    func testScrollingTheCourseOpensNoLesson() {
        let app = launch(["GT_DEMO_LEARN_AT": "complete", "GT_DEMO_COURSE_SHEET": "1"],
                         korean: false, accessibility: false)
        let course = app.scrollViews["course-sheet"]
        XCTAssertTrue(course.waitForExistence(timeout: 20))
        let lessons = course.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'course-lesson-'"))
        let middle = CGVector(dx: 0.5, dy: 0.5)
        let lesson = lessons.element(boundBy: lessons.count / 2)
        app.bringIntoReach(lesson, on: course, below: app.buttons["course-sheet-close"].frame.maxY + 160)
        for distance in [-140, 140] as [CGFloat] {
            let before = lesson.frame.midY
            lesson.coordinate(withNormalizedOffset: middle).slowDrag(by: CGVector(dx: 0, dy: distance))
            XCTAssertTrue(course.exists, "A scroll by \(distance) opened a lesson")
            lesson.waitForStableFrame()
            XCTAssertEqual(lesson.frame.midY - before, distance, accuracy: 40, "The course scrolls")
        }
        lesson.coordinate(withNormalizedOffset: middle).tap()
        XCTAssertTrue(course.waitForNonExistence(timeout: 5), "A tap opens the lesson")
    }

    /// On iOS 17, SwiftUI also gives the tap that closes a menu to the button under the finger.
    func testTapBesideAnOpenMenuPressesNothing() {
        var app = launch(["GT_DEMO_TAB": "play", "GT_DEMO_PRACTICE": "1"], korean: false, accessibility: false)
        let raise = app.buttons["free-raise"]
        XCTAssertTrue(raise.waitForExistence(timeout: 20))
        expectation(for: NSPredicate(format: "enabled == true"), evaluatedWith: raise)
        waitForExpectations(timeout: 20)
        raise.tap()
        openMenu("free-game-menu", showing: "free-menu-quest", andTapBesideItOn: "free-raise-confirm", in: app)
        app.terminate()

        app = launch(["GT_DEMO_TAB": "play"], korean: false, accessibility: false)
        let setup = app.buttons["play-custom"]
        XCTAssertTrue(setup.waitForExistence(timeout: 15))
        app.bringIntoReach(setup)
        setup.tap()
        openMenu("seat-style-1", showing: "Casual", andTapBesideItOn: "table-start", in: app)
    }

    /// The tap closes the menu, the button waits for the next one.
    private func openMenu(_ menu: String, showing item: String, andTapBesideItOn identifier: String,
                          in app: XCUIApplication) {
        let button = app.buttons[identifier]
        XCTAssertTrue(button.waitForExistence(timeout: 10))
        button.waitForStableFrame()
        // The page has no elements while the menu is open, so the place is noted before.
        let spot = app.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: button.frame.midX, dy: button.frame.midY))
        app.buttons[menu].tap()
        let choice = app.collectionViews.buttons[item]
        XCTAssertTrue(choice.waitForExistence(timeout: 5))
        choice.waitForStableFrame()
        spot.tap()
        XCTAssertTrue(choice.waitForNonExistence(timeout: 20), "A tap beside the menu closes it")
        XCTAssertFalse(button.waitForNonExistence(timeout: 2), "Closing the menu pressed \(identifier)")
        button.tap()
        XCTAssertTrue(button.waitForNonExistence(timeout: 10), "The next tap works")
    }

    /// A swipe back beside the open menu closes the menu, and the table stays.
    func testSwipeBesideAnOpenMenuKeepsTheTable() {
        let app = launch(["GT_DEMO_TAB": "play", "GT_DEMO_PRACTICE": "1"], korean: false, accessibility: false)
        let menu = app.buttons["free-game-menu"], quest = app.buttons["free-menu-quest"]
        XCTAssertTrue(menu.waitForExistence(timeout: 20))
        menu.waitForStableFrame()
        menu.tap()
        XCTAssertTrue(quest.waitForExistence(timeout: 5))
        quest.waitForStableFrame()
        let edge = app.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: 8, dy: app.frame.height * 0.6))
        edge.slowDrag(by: CGVector(dx: 160, dy: 0))
        XCTAssertTrue(quest.waitForNonExistence(timeout: 20), "The swipe closes the menu")
        XCTAssertFalse(menu.waitForNonExistence(timeout: 2), "The table is still open")
        edge.slowDrag(by: CGVector(dx: 160, dy: 0))
        XCTAssertTrue(menu.waitForNonExistence(timeout: 5), "The next swipe goes back")
    }

    private func launch(_ environment: [String: String], korean: Bool,
                        accessibility: Bool) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", korean ? "(ko)" : "(en)",
                               "-glassTable.language", korean ? "korean" : "english",
                               "-appAppearance", korean ? "dark" : "light",
                               "-UIPreferredContentSizeCategoryName", accessibility
                               ? "UICTContentSizeCategoryAccessibilityXXXL" : "UICTContentSizeCategoryL"]
        app.launchEnvironment = environment.merging([
            "GT_TEST_STORE_ID": UUID().uuidString, "GT_TEST_FIRST_LESSON": "0",
            "GT_TEST_FIRST_PLACEMENT": "0", "GT_DEMO_SEED": "1"
        ]) { value, _ in value }
        app.launch()
        return app
    }

    private func capture(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func exercise(korean: Bool, accessibility: Bool) {
        let suffix = korean ? "ko-dark-AX5" : "en-light-large"
        var app = launch(["GT_DEMO_FIRST_LESSON": "pot"], korean: korean,
                         accessibility: accessibility)
        let skip = app.buttons["firstLesson.skip"]
        XCTAssertTrue(skip.waitForExistence(timeout: 15))
        XCTAssertTrue(skip.isHittable)
        XCTAssertGreaterThanOrEqual(skip.frame.height, smallestTapTarget)
        capture(app, "navigation-lesson-\(suffix)")
        print("NAVIGATION_TEXT_HOLD epoch=\(Date().timeIntervalSince1970) mode=\(suffix)")
        skip.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .press(forDuration: 2, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.6)))
        XCTAssertTrue(skip.exists, "Dragging away cancels the navigation text action")
        // Let the cancelled press settle first; a tap ~170ms later was dropped once on CI.
        skip.waitForStableFrame()
        XCTAssertTrue(skip.isHittable)
        skip.tap()
        expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: skip)
        waitForExpectations(timeout: 10)
        app.terminate()

        app = launch(["GT_DEMO_SETTINGS": "1", "GT_DEMO_GLOSSARY": "1"],
                     korean: korean, accessibility: accessibility)
        let close = app.buttons["glossary-close"]
        XCTAssertTrue(close.waitForExistence(timeout: 15))
        XCTAssertEqual(close.label, korean ? "닫기" : "Close")
        XCTAssertGreaterThanOrEqual(close.frame.width, smallestTapTarget)
        XCTAssertGreaterThanOrEqual(close.frame.height, smallestTapTarget)
        let closeFrame = close.frame
        capture(app, "navigation-glossary-\(suffix)")
        print("NAVIGATION_GLYPH_HOLD epoch=\(Date().timeIntervalSince1970) mode=\(suffix)")
        let closeCenter = close.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        closeCenter.press(forDuration: 2, thenDragTo: closeCenter.withOffset(CGVector(dx: 200, dy: 0)))
        XCTAssertTrue(close.exists, "Dragging away cancels sheet dismissal")
        let list = app.scrollViews["glossary-list"]
        XCTAssertTrue(list.exists)
        let first = app.buttons["glossary-entry-chip"]
        XCTAssertTrue(first.exists)
        let firstY = first.frame.minY
        list.swipeUp()
        XCTAssertNotEqual(first.frame.minY, firstY, "The list remains scrollable below the navigation bar")
        XCTAssertEqual(close.frame, closeFrame)
        XCTAssertTrue(close.isHittable)
        capture(app, "navigation-glossary-scrolled-\(suffix)")
        close.tap()
        expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: close)
        waitForExpectations(timeout: 10)
        app.terminate()

        app = launch(["GT_DEMO_TAB": "play", "GT_DEMO_PRACTICE": "1",
                      "GT_DEMO_FREE_PHASE": "raise-open"], korean: korean,
                     accessibility: accessibility)
        let menu = app.buttons["free-game-menu"]
        XCTAssertTrue(menu.waitForExistence(timeout: 15))
        let hero = app.otherElements["practice-0"]
        let pot = app.descendants(matching: .any)["table-pot"]
        XCTAssertTrue(hero.exists)
        XCTAssertTrue(pot.exists)
        let amount = app.staticTexts["free-raise-amount"]
        let originalHero = hero.label, originalPot = pot.label, originalAmount = amount.label
        XCTAssertFalse(originalHero.isEmpty)
        XCTAssertFalse(originalPot.isEmpty)
        capture(app, "navigation-free-\(suffix)")
        menu.tap()
        let endGame = app.buttons[korean ? "게임 마치기" : "End game"]
        XCTAssertTrue(endGame.waitForExistence(timeout: 5))
        let newGame = app.buttons[korean ? "새 테이블 만들기" : "Set up a new table"]
        XCTAssertTrue(newGame.exists)
        capture(app, "navigation-menu-open-\(suffix)")
        XCTAssertNotNil(pressBelowGameMenu(in: app), "The open menu leaves a clear spot below it")
        XCTAssertTrue(endGame.waitForNonExistence(timeout: 20), "A press outside the menu closes it")
        XCTAssertEqual(amount.label, originalAmount, "and presses nothing below")
        app.buttons["free-raise-cancel"].tap()
        XCTAssertTrue(app.buttons["free-raise"].exists)
        XCTAssertEqual(hero.label, originalHero)
        XCTAssertEqual(pot.label, originalPot)
        XCTAssertFalse(app.buttons["free-next-hand"].exists)
        let tableClose = app.buttons[korean ? "닫기" : "Close"].firstMatch
        XCTAssertTrue(tableClose.isHittable)
        tableClose.tap()
        expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: menu)
        waitForExpectations(timeout: 10)
        app.terminate()

        app = launch(["GT_DEMO_TAB": "play"], korean: korean, accessibility: accessibility)
        let quick = app.buttons["play-custom"]
        XCTAssertTrue(quick.waitForExistence(timeout: 15))
        for _ in 0..<8 where !quick.isHittable { app.swipeUp() }
        XCTAssertTrue(quick.isHittable)
        quick.tap()
        let back = app.buttons[korean ? "플레이로" : "Back to Play"]
        XCTAssertTrue(back.waitForExistence(timeout: 10))
        capture(app, "navigation-back-\(suffix)")
        back.tap()
        XCTAssertTrue(quick.waitForExistence(timeout: 10))
        XCTAssertFalse(back.exists)
    }
}
