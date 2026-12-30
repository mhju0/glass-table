import XCTest

final class NativeRefinementTests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    private func application(_ code: String = "en", activity: String? = nil) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(\(code))", "-glassTable.language", code == "ko" ? "korean" : "english"]
        app.launchEnvironment = ["GT_TEST_STORE_ID": UUID().uuidString, "GT_TEST_FIRST_LESSON": "0"]
        if let activity {
            app.launchEnvironment["GT_DEMO_ACTIVITY"] = activity
            app.launchEnvironment["GT_DEMO_TAB"] = "records"
        }
        return app
    }

    /// The week line counts a day with a wrong or helped answer; a row with no answer
    /// is no practice, so a learner with only that sees the start card instead.
    func testWeekLineCountsWrongAndHelpedAnswersButNotEmptyRows() {
        for code in ["ko", "en"] {
            for fixture in ["help-only", "wrong", "helped"] {
                let app = application(code, activity: fixture)
                app.launch()
                let week = app.descendants(matching: .any)["progress-week"]
                if fixture == "help-only" {
                    XCTAssertTrue(app.descendants(matching: .any)["progress-start"].waitForExistence(timeout: 15))
                    XCTAssertFalse(week.exists)
                } else {
                    XCTAssertTrue(week.waitForExistence(timeout: 15))
                    XCTAssertEqual(week.label, code == "ko" ? "이번 주 · 1일 연습" : "This week · 1 day", fixture)
                }
                XCTAssertFalse(app.staticTexts["With help"].exists)
                XCTAssertFalse(app.staticTexts["도움 받음"].exists)
                app.terminate()
            }
        }
    }

    func testRecordsContinuationOpensLearn() {
        let app = application(activity: "completed")
        app.launch()
        let button = app.buttons["records-continue"]
        XCTAssertTrue(button.waitForExistence(timeout: 15))
        button.tap()
        XCTAssertTrue(app.buttons["learn-view-course"].waitForExistence(timeout: 5))
        XCTAssertFalse(button.exists)
    }

    func testLessonSummaryNamesTheTopicWithoutPublicHelpCounts() {
        for code in ["ko", "en"] {
            let app = application(code)
            app.launchEnvironment["GT_DEMO_NODE"] = "u1-showdown"
            app.launchEnvironment["GT_DEMO_SESSION_COMPLETE"] = "1"
            app.launch()
            XCTAssertTrue(app.staticTexts[code == "ko" ? "레슨 통과" : "Lesson passed"].waitForExistence(timeout: 15))
            XCTAssertTrue(app.staticTexts[code == "ko" ? "누가 이길까요?" : "Who wins?"].exists)
            XCTAssertFalse(app.descendants(matching: .any)["summary-helped"].exists)
            XCTAssertFalse(app.staticTexts["All answers were on target"].exists)
            app.terminate()
        }
    }

    /// Owner, 2026-10-14: under the pass mark the lesson offers a retry with new cards,
    /// the explanation and a way on, never the plain next-lesson button.
    func testLessonUnderThePassMarkOffersARetryAndAWayOn() {
        for code in ["ko", "en"] {
            let app = application(code)
            app.launchEnvironment["GT_DEMO_NODE"] = "u2-outs"
            app.launchEnvironment["GT_DEMO_SESSION_COMPLETE"] = "1"
            app.launchEnvironment["GT_DEMO_SESSION_MARKS"] = "rww"
            app.launch()
            XCTAssertTrue(app.staticTexts[code == "ko" ? "아직 통과 전이에요" : "Not passed yet"].waitForExistence(timeout: 15))
            XCTAssertTrue(app.staticTexts[code == "ko" ? "3문제 중 1개를 맞혔어요. 2개부터 통과예요."
                                                       : "You got 1 of 3 right. You need 2 to pass."].exists)
            for id in ["summary-retry", "summary-explain", "summary-go-on", "summary-done"] {
                XCTAssertTrue(app.buttons[id].exists, id)
            }
            XCTAssertFalse(app.buttons["summary-next-lesson"].exists)
            app.terminate()
        }
    }

    func testFinishedHandHasNoHintAndOpensHistory() {
        let app = application()
        app.launchEnvironment.merge(["GT_DEMO_TAB": "play", "GT_DEMO_PRACTICE": "1",
                                    "GT_DEMO_FREE_PHASE": "result-review", "GT_DEMO_FREE_BACK": "hint"], uniquingKeysWith: { _, new in new })
        app.launch()
        XCTAssertTrue(app.buttons["free-next-hand"].waitForExistence(timeout: 15))
        XCTAssertFalse(app.buttons["free-hint-show"].exists, "A finished hand has no decision to hint")
        XCTAssertFalse(app.descendants(matching: .any)["free-hint"].exists)
        app.buttons["free-game-menu"].tap()
        let history = app.buttons["free-menu-history"]
        XCTAssertTrue(history.waitForExistence(timeout: 5))
        history.tap()
        XCTAssertTrue(app.descendants(matching: .any)["free-decision-review"].waitForExistence(timeout: 5))
    }
    func testLargeTextActionRowsAreReadableAndReachableInBothLanguages() {
        for code in ["ko", "en"] {
            let app = application(code)
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
            app.launchEnvironment.merge(["GT_DEMO_TAB": "play", "GT_DEMO_PRACTICE": "1", "GT_DEMO_PLAYERS": "2"], uniquingKeysWith: { _, new in new })
            app.launch()
            let fold = app.buttons["free-fold"]
            XCTAssertTrue(fold.waitForExistence(timeout: 15))
            expectation(for: NSPredicate(format: "enabled == true"), evaluatedWith: fold)
            waitForExpectations(timeout: 20)
            let call = app.buttons["free-call"]
            let raise = app.buttons["free-raise"]
            for control in [fold, call, raise] {
                XCTAssertGreaterThan(control.frame.width, app.frame.width * 0.65)
                XCTAssertGreaterThanOrEqual(control.frame.height, smallestTapTarget)
            }
            XCTAssertLessThan(fold.frame.maxY, call.frame.minY)
            XCTAssertLessThan(call.frame.maxY, raise.frame.minY)
            let dock = app.scrollViews["free-dock-content"]
            func reveal(_ control: XCUIElement) {
                for _ in 0..<12 {
                    if control.isHittable && control.frame.maxY <= app.frame.maxY - 20 { return }
                    if control.frame.minY < dock.frame.minY { dock.swipeDown() }
                    else { dock.swipeUp() }
                }
                XCTAssertTrue(control.isHittable)
            }
            reveal(raise)
            let shot = XCTAttachment(screenshot: app.screenshot())
            shot.name = "readable-action-rows-AX5-\(code)"; shot.lifetime = .keepAlways; add(shot)
            raise.tap()
            let cancel = app.buttons["free-raise-cancel"]
            XCTAssertTrue(cancel.waitForExistence(timeout: 5))
            cancel.tap()
            reveal(fold)
            fold.tap()
            XCTAssertTrue(app.buttons["free-next-hand"].waitForExistence(timeout: 20))
            app.terminate()
        }
    }

    func testRecordsContinueClearsTheTabBarAtLargeTextInBothLanguages() {
        for code in ["ko", "en"] {
            let app = application(code, activity: "completed")
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
            app.launch()
            let button = app.buttons["records-continue"]
            XCTAssertTrue(button.waitForExistence(timeout: 15))
            let tabs = app.tabBars.firstMatch
            for _ in 0..<12 {
                if button.isHittable && button.frame.maxY < tabs.frame.minY { break }
                app.swipeUp()
            }
            XCTAssertTrue(button.isHittable)
            XCTAssertLessThan(button.frame.maxY, tabs.frame.minY)
            button.tap()
            XCTAssertTrue(app.buttons["learn-view-course"].waitForExistence(timeout: 5))
            XCTAssertFalse(button.exists)
            app.terminate()
        }
    }

    func testDetailedRecordsDoNotCategorizeHelpUse() {
        let app = application(activity: "helped")
        app.launch()
        let details = app.buttons["records-details"]
        XCTAssertTrue(details.waitForExistence(timeout: 15))
        details.tap()
        for _ in 0..<8 {
            if app.staticTexts["Practice over time"].exists { break }
            app.swipeUp()
        }
        XCTAssertTrue(app.staticTexts["Practice over time"].exists)
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "With help")).firstMatch.exists)
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Solo")).firstMatch.exists)
    }

}
