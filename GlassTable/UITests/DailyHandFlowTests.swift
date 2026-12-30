// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import XCTest

/// D78: Learn offers today's hand one tap away. The decision comes first, the reveal
/// follows, a line says a new hand comes tomorrow, and Learn then shows the hand as done.
final class DailyHandFlowTests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    private func launch(_ code: String, accessibility: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(\(code))", "-glassTable.language", code == "ko" ? "korean" : "english"]
        if accessibility {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        }
        app.launchEnvironment = ["GT_TEST_STORE_ID": UUID().uuidString, "GT_TEST_FIRST_LESSON": "0",
                                 "GT_DEMO_LANGUAGE": code, "GT_DEMO_TAB": "learn",
                                 "GT_DEMO_DAILY_UNLOCKED": "1"]
        app.launch()
        return app
    }

    func testKOAnswerTodaysHandThenLearnShowsItSolved() {
        let app = launch("ko")
        let entry = app.buttons["learn-daily-hand"]
        app.reveal(entry, "Today's hand entry")
        XCTAssertTrue(entry.label.contains("오늘의 한 판"), entry.label)
        entry.tap()
        XCTAssertTrue(app.descendants(matching: .any)["daily-hand"].waitForExistence(timeout: 10))
        let tomorrow = app.staticTexts["daily-hand-tomorrow"]
        XCTAssertFalse(tomorrow.exists, "Nothing is revealed before the decision")
        let call = app.buttons["callfold-call"]
        XCTAssertTrue(call.waitForExistence(timeout: 10))
        call.tap()
        XCTAssertTrue(tomorrow.waitForExistence(timeout: 10))
        XCTAssertEqual(tomorrow.label, "내일 새 판이 나와요")
        let finish = app.buttons["daily-hand-finish"]
        XCTAssertTrue(finish.isHittable)
        finish.tap()
        let done = app.buttons["learn-daily-hand-done"]
        XCTAssertTrue(done.waitForExistence(timeout: 10))
        XCTAssertTrue(done.label.contains("오늘의 한 판 완료"), done.label)
        done.tap()
        XCTAssertTrue(app.descendants(matching: .any)["daily-hand-answered"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["daily-hand-tomorrow"].exists)
    }

    func testENFoldThenLearnShowsItSolved() {
        let app = launch("en")
        let entry = app.buttons["learn-daily-hand"]
        app.reveal(entry, "Today's hand entry")
        entry.tap()
        let fold = app.buttons["Fold"]
        XCTAssertTrue(fold.waitForExistence(timeout: 10))
        fold.tap()
        XCTAssertTrue(app.staticTexts["New hand tomorrow"].waitForExistence(timeout: 10))
        app.buttons["daily-hand-finish"].tap()
        XCTAssertTrue(app.buttons["learn-daily-hand-done"].waitForExistence(timeout: 10))
    }

    func testAnsweredHandOpensTheShareSheet() {
        let app = launch("en")
        let entry = app.buttons["learn-daily-hand"]
        app.reveal(entry, "Today's hand entry")
        entry.tap()
        let fold = app.buttons["Fold"]
        XCTAssertTrue(fold.waitForExistence(timeout: 10))
        fold.tap()
        let share = app.buttons["daily-hand-share"]
        app.reveal(share, "Send to a friend")
        share.tap()
        XCTAssertTrue(app.otherElements["ActivityListView"].waitForExistence(timeout: 30), "no share sheet")
    }

    func testAX5ReachesTheAnswerAndBothDoneButtons() {
        let app = launch("ko", accessibility: true)
        let entry = app.buttons["learn-daily-hand"]
        app.reveal(entry, "Today's hand entry")
        entry.tap()
        let call = app.buttons["callfold-call"]
        app.reveal(call, "Call at AX5")
        capture(app, name: "ax5-daily-hand-choices")
        call.tap()
        let finish = app.buttons["daily-hand-finish"]
        app.reveal(finish, "Finish after answering")
        XCTAssertEqual(app.staticTexts["daily-hand-tomorrow"].label, "내일 새 판이 나와요")
        finish.tap()
        let done = app.buttons["learn-daily-hand-done"]
        app.reveal(done, "Solved daily hand")
        capture(app, name: "ax5-learn-daily-done")
        done.tap()
        app.reveal(finish, "Close after reopening the solved hand")
        capture(app, name: "ax5-daily-hand-reopened")
        finish.tap()
        XCTAssertTrue(done.waitForExistence(timeout: 10))
    }

    private func capture(_ app: XCUIApplication, name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// A learner who has not met a call-or-fold question yet does not see Today's hand.
    func testTodaysHandWaitsForTheFirstCallFoldQuestion() {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(ko)", "-glassTable.language", "korean"]
        app.launchEnvironment = ["GT_TEST_STORE_ID": UUID().uuidString, "GT_TEST_FIRST_LESSON": "0",
                                 "GT_DEMO_LANGUAGE": "ko", "GT_DEMO_TAB": "learn"]
        app.launch()
        XCTAssertTrue(app.buttons["learn-study"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["learn-daily-hand"].exists)

        app.terminate()
        app.launchEnvironment["GT_TEST_STORE_ID"] = UUID().uuidString
        app.launchEnvironment["GT_DEMO_LEARN_AT"] = "h7"
        app.launch()
        app.reveal(app.buttons["learn-daily-hand"], "Today's hand after the course asked call or fold")
    }
}
