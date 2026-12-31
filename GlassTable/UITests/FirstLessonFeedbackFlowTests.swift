import XCTest
import GlassTableDrills

final class FirstLessonFeedbackFlowTests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    func testEnglishGuideCompletesFiveRequiredComparisons() { exercise(english: true, accessibility: false) }
    func testKoreanGuideCompletesFiveRequiredComparisonsAX5() { exercise(english: false, accessibility: true) }

    /// The strip that took the swipe back once lay over the start of every choice.
    func testChoiceWorksFromItsStartAndASwipeFromTheEdgeGoesBack() {
        let app = XCUIApplication()
        app.launchEnvironment = ["GT_TEST_STORE_ID": UUID().uuidString, "GT_TEST_FIRST_LESSON": "1"]
        app.launchArguments = ["-glassTable.language", "english"]
        app.launch()
        let start = app.buttons["firstLesson.start"]
        XCTAssertTrue(start.waitForExistence(timeout: 15))
        start.tap()
        let next = app.buttons["firstLesson.next"]
        XCTAssertTrue(next.waitForExistence(timeout: 5))
        next.waitForStableFrame()
        next.tap()
        let choice = app.buttons["firstLesson.choice.0"]
        XCTAssertTrue(choice.waitForExistence(timeout: 5))
        choice.waitForStableFrame()
        choice.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.5)).withOffset(CGVector(dx: 5, dy: 0)).tap()
        let verdict = app.descendants(matching: .any)["firstLesson.verdict"]
        XCTAssertTrue(verdict.waitForExistence(timeout: 5), "A tap at the start of \(choice.frame)")

        func swipeBack(_ speed: XCUIGestureVelocity) {
            let edge = app.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.5)).withOffset(CGVector(dx: 10, dy: 0))
            edge.press(forDuration: 0.05, thenDragTo: edge.withOffset(CGVector(dx: 220, dy: 0)),
                       withVelocity: speed, thenHoldForDuration: 0.1)
        }
        swipeBack(.default)
        XCTAssertTrue(verdict.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["firstLesson.question"].exists, "The question opens again")
        swipeBack(.slow)
        XCTAssertTrue(app.staticTexts["firstLesson.teachPair.heading"].waitForExistence(timeout: 5))
    }

    private func exercise(english: Bool, accessibility: Bool) {
        let app = XCUIApplication()
        app.launchEnvironment = ["GT_TEST_STORE_ID": UUID().uuidString, "GT_TEST_FIRST_LESSON": "1"]
        app.launchArguments = ["-glassTable.language", english ? "english" : "korean"]
        if accessibility {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        }
        app.launch()
        let start = app.buttons["firstLesson.start"]
        XCTAssertTrue(start.waitForExistence(timeout: 15))
        start.tap()
        let teachNext = app.buttons["firstLesson.next"]
        XCTAssertTrue(teachNext.waitForExistence(timeout: 5))
        for _ in 0..<10 where !teachNext.isHittable { app.swipeUp() }
        teachNext.tap()
        func tap(_ element: XCUIElement) {
            XCTAssertTrue(element.waitForExistence(timeout: 5))
            for _ in 0..<10 where !element.isHittable { app.swipeUp() }
            XCTAssertTrue(element.isHittable)
            element.tap()
        }
        let hero = app.buttons["firstLesson.choice.0"]
        let verdict = app.descendants(matching: .any)["firstLesson.verdict"]
        let next = app.buttons["firstLesson.next"]
        let loser = 1 - FirstLesson.requiredComparisons(seed: 0)[0].spot.winner
        tap(app.buttons["firstLesson.choice.\(loser)"])
        XCTAssertTrue(verdict.waitForExistence(timeout: 5))
        let initialVerdict = verdict.label
        let repeated = app.descendants(matching: .any).matching(NSPredicate(
            format: "label BEGINSWITH %@", english ? "Review this one" : "다시 살펴볼까요?")).firstMatch
        XCTAssertFalse(repeated.exists, "The cards already mark the answer; the guide does not repeat both choices.")
        tap(next)
        tap(app.buttons["firstLesson.previous"])
        // Previous reopens the comparison unanswered; picking again shows a fresh verdict.
        XCTAssertTrue(app.staticTexts["firstLesson.question"].waitForExistence(timeout: 5))
        XCTAssertFalse(verdict.exists, "Previous reopens the question unanswered.")
        tap(app.buttons["firstLesson.choice.\(loser)"])
        XCTAssertTrue(verdict.waitForExistence(timeout: 5))
        XCTAssertEqual(verdict.label, initialVerdict)
        tap(next)
        for index in 2...5 {
            let progress = app.staticTexts[english ? "Comparison \(index)/5" : "비교 \(index)/5"]
            XCTAssertTrue(progress.waitForExistence(timeout: 5))
            XCTAssertTrue(app.staticTexts["firstLesson.rule"].exists)
            tap(hero)
            XCTAssertTrue(verdict.waitForExistence(timeout: 5))
            let windowBottom = app.windows.firstMatch.frame.maxY
            let lesson = app.scrollViews.firstMatch
            for _ in 0..<10 {
                next.waitForStableFrame()
                if next.isHittable, next.frame.maxY <= windowBottom { break }
                lesson.swipeUp()
            }
            XCTAssertTrue(next.isHittable)
            XCTAssertLessThanOrEqual(next.frame.maxY, windowBottom)
            let attachment = XCTAttachment(screenshot: app.screenshot())
            attachment.name = "first-guide-required-\(english ? "en" : "ko-ax5")-\(index)"
            attachment.lifetime = .keepAlways
            add(attachment)
            tap(next)
        }
        // The five required comparisons lead to actions, then the wrap-up.
        tap(next)
        XCTAssertTrue(app.buttons["firstLesson.finish"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["firstLesson.moreComparisons"].exists)
        tap(app.buttons["firstLesson.finish"])
        XCTAssertTrue(app.buttons["unit-a-close"].waitForExistence(timeout: 5))
    }
}
