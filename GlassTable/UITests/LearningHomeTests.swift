// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import XCTest

/// D68 (owner, 2026-12-02): Progress opens from Learn as a flat ledger, Settings keeps
/// file actions on one Backup and restore page, and a saved game's replay can open a
/// course question and come back to the same step, even after a relaunch.
final class LearningHomeTests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    private func launch(_ code: String, _ environment: [String: String], store: String = UUID().uuidString,
                        ax: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(\(code))", "-glassTable.language", code == "ko" ? "korean" : "english"]
        if ax { app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"] }
        app.launchEnvironment = ["GT_TEST_STORE_ID": store, "GT_TEST_FIRST_LESSON": "0",
                                 "GT_DEMO_LANGUAGE": code].merging(environment) { _, new in new }
        app.launch()
        return app
    }

    private func capture(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name; shot.lifetime = .keepAlways; add(shot)
    }

    func testENFreshProgressSaysNotYetAndNeverZeroOfZero() { freshProgress("en", ax: false) }
    func testKOFreshProgressSaysNotYetAndNeverZeroOfZero() { freshProgress("ko", ax: false) }
    func testKOAXFreshProgressReachesActivityAndBack() { freshProgress("ko", ax: true) }

    private func freshProgress(_ code: String, ax: Bool) {
        let ko = code == "ko"
        let app = launch(code, [:], ax: ax)
        app.openProgress()
        let first = app.descendants(matching: .any)["progress-lesson-first"]
        XCTAssertFalse(first.exists)
        let history = app.buttons["progress-answer-history"]
        app.reveal(history, "Answer history")
        history.tap()
        XCTAssertTrue(first.waitForExistence(timeout: 10))
        XCTAssertTrue(first.label.contains(ko ? "아직 없어요" : "Not yet"), first.label)
        let zero = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@ OR label CONTAINS %@",
                                                        "0 of 0", "0개 중 0"))
        XCTAssertEqual(zero.count, 0, "A count with no answers never reads 0 of 0")
        XCTAssertTrue(app.descendants(matching: .any)["progress-next"].exists)
        capture(app, "\(code)-\(ax ? "ax5" : "large")-progress-fresh")
        let lastSkill = app.descendants(matching: .any)["progress-skill-position"]
        app.reveal(lastSkill, "Last skill in answer history")
        let upperEdge = app.buttons["progress-back"].frame.maxY + 8
        let lowerEdge = app.tabBars.firstMatch.frame.minY - 8
        for _ in 0..<12 {
            if history.isHittable, history.frame.minY >= upperEdge, history.frame.maxY <= lowerEdge { break }
            if history.frame.midY < (upperEdge + lowerEdge) / 2 { app.swipeDown() } else { app.swipeUp() }
        }
        XCTAssertTrue(history.isHittable)
        XCTAssertGreaterThanOrEqual(history.frame.minY, upperEdge)
        XCTAssertLessThanOrEqual(history.frame.maxY, lowerEdge)
        history.tap()
        XCTAssertTrue(first.waitForNonExistence(timeout: 5))
        XCTAssertFalse(lastSkill.exists)
        let activity = app.buttons["progress-activity"]
        app.reveal(activity, "Activity")
        activity.tap()
        XCTAssertTrue(app.buttons["records-details"].waitForExistence(timeout: 10))
        app.buttons["activity-back"].tap()
        XCTAssertTrue(app.buttons["progress-back"].waitForExistence(timeout: 10))
        app.buttons["progress-back"].tap()
        XCTAssertTrue(app.learnDeck.waitForExistence(timeout: 10))
        XCTAssertEqual(app.tabBars.buttons.count, 3)
    }

    func testAXBackupResetConfirmationCanBeCancelled() {
        let app = launch("en", ["GT_DEMO_SETTINGS": "1", "GT_DEMO_BACKUP": "1"], ax: true)
        let reset = app.buttons["backup-reset"]
        app.reveal(reset, "Reset progress")
        reset.tap()
        XCTAssertTrue(app.staticTexts["Delete all local progress?"].waitForExistence(timeout: 10))
        let destructive = app.buttons["backup-decision-confirm"]
        app.reveal(destructive, "Delete progress and start over")
        let cancel = app.buttons["backup-decision-cancel"]
        app.reveal(cancel, "Cancel")
        cancel.tap()
        XCTAssertTrue(cancel.waitForNonExistence(timeout: 10))
        app.reveal(reset, "Reset progress")
    }

    func testSavedLessonResultsOpenBeforeFinishingTheUnit() {
        let app = launch("en", ["GT_DEMO_TAB": "progress", "GT_DEMO_LEARN_AT": "a2"], ax: true)
        let results = app.buttons["progress-lesson-results"]
        app.reveal(results, "Lesson results")
        results.tap()
        let first = app.buttons["lesson-results-a1"]
        XCTAssertTrue(first.waitForExistence(timeout: 10))
        first.tap()
        XCTAssertTrue(app.staticTexts["learn-lesson-result-title"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["course-review-submit"].exists)
        app.buttons["learn-lesson-result-close"].tap()
        app.buttons["lesson-results-back"].tap()
        XCTAssertTrue(app.buttons["progress-back"].waitForExistence(timeout: 10))
    }

    func testENBackupPageKeepsResetLastAndApart() { backup("en") }
    func testKOBackupPageKeepsResetLastAndApart() { backup("ko") }

    private func revealReplayPractice(_ button: XCUIElement, in app: XCUIApplication) {
        let scroll = app.scrollViews["coach-scroll"]
        let next = app.buttons["coach-next"]
        let footer = next.exists ? next : app.buttons["coach-done"]
        XCTAssertTrue(footer.waitForExistence(timeout: 5))
        XCTAssertTrue(button.waitForExistence(timeout: 5))
        let top = max(scroll.frame.minY, app.buttons["coach-close"].frame.maxY)
        let bottom = min(scroll.frame.maxY, footer.frame.minY - 8)
        for _ in 0..<12 {
            button.waitForStableFrame()
            let frame = button.frame
            if button.isHittable, frame.minY >= top, frame.maxY <= bottom { return }
            let below = frame.maxY > bottom
            let startY = below ? min(frame.minY - 24, bottom - 40) : max(frame.maxY + 24, top + 40)
            let endY = below ? max(top + 12, startY - 135) : min(bottom - 12, startY + 135)
            let point = app.coordinate(withNormalizedOffset: .zero)
                .withOffset(CGVector(dx: scroll.frame.midX, dy: startY))
            point.slowDrag(by: CGVector(dx: 0, dy: endY - startY))
        }
        XCTFail("Replay practice is outside the scrollable area")
    }

    func testKOShowdownPracticeReturnsToTheFinalFrameAtAX5() {
        let app = launch("ko", ["GT_DEMO_TAB": "play", "GT_DEMO_BRIDGE": "1",
                                "GT_DEMO_REPLAY_BRIDGE": "showdown"], ax: true)
        let progress = app.staticTexts["coach-progress"]
        XCTAssertTrue(progress.waitForExistence(timeout: 15))
        let finalStep = progress.label
        let practice = app.buttons["coach-bridge-showdown"]
        app.reveal(practice, "Best-five practice")
        practice.tap()
        XCTAssertTrue(app.buttons["course-review-submit"].waitForExistence(timeout: 10))
        app.buttons["course-review-close"].tap()
        XCTAssertTrue(progress.waitForExistence(timeout: 10))
        XCTAssertEqual(progress.label, finalStep)
    }

    func testRetryingAReplayWriteOpensItsQuestionAndReturnsToItsStep() throws {
        for failure in ["start", "done"] {
            let app = launch("en", ["GT_DEMO_TAB": "play", "GT_DEMO_BRIDGE": "1",
                                    "GT_DEMO_REPLAY_BRIDGE": "call-price", "GT_TEST_REPLAY_SAVE_FAILURE": failure])
            let frame = app.staticTexts["coach-progress"]
            XCTAssertTrue(frame.waitForExistence(timeout: 15))
            let step = frame.label
            let practice = app.buttons["coach-bridge-call-price"]
            revealReplayPractice(practice, in: app)
            practice.tap()
            if failure == "start" {
                try retryReplaySave(in: app, phase: failure)
            }
            let submit = app.buttons["course-review-submit"]
            XCTAssertTrue(submit.waitForExistence(timeout: 12))
            if failure == "start" {
                app.buttons["course-review-close"].tap()
            } else {
                let done = app.buttons["course-review-done"]
                for _ in 0..<8 where !done.exists {
                    if submit.exists {
                        let choice = app.buttons["course-review-choice-0"]
                        app.reveal(choice, "Answer choice")
                        choice.tap()
                        submit.tap()
                    }
                    let next = app.buttons["course-review-next"]
                    XCTAssertTrue(next.waitForExistence(timeout: 5))
                    next.tap()
                }
                XCTAssertTrue(done.waitForExistence(timeout: 5))
                done.tap()
                try retryReplaySave(in: app, phase: failure)
            }
            XCTAssertTrue(frame.waitForExistence(timeout: 12))
            XCTAssertEqual(frame.label, step)
            app.terminate()
        }
    }

    private func retryReplaySave(in app: XCUIApplication, phase: String) throws {
        let buttons = app.buttons.matching(identifier: "Retry save")
        // XCTest also lists save notices in the views covered by the replay.
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            buttons.allElementsBoundByIndex.contains(where: \.isHittable)
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 8), .completed)
        let visible = buttons.allElementsBoundByIndex.filter(\.isHittable)
        capture(app, "replay-\(phase)-save-failure")
        XCTAssertEqual(visible.count, 1)
        try XCTUnwrap(visible.first).tap()
    }

    private func backup(_ code: String) {
        let app = launch(code, ["GT_DEMO_SETTINGS": "1"])
        let row = app.buttons["settings-backup"]
        app.reveal(row, "Backup and restore")
        row.tap()
        let export = app.buttons["backup-export"]
        let restore = app.buttons["backup-import"]
        let reset = app.buttons["backup-reset"]
        XCTAssertTrue(export.waitForExistence(timeout: 10))
        XCTAssertTrue(restore.exists && reset.exists)
        XCTAssertLessThan(export.frame.maxY, restore.frame.minY + 1)
        XCTAssertGreaterThan(reset.frame.minY, restore.frame.maxY + 4, "Reset sits apart, after the file actions")
        capture(app, "\(code)-backup-page")
        app.buttons["backup-back"].tap()
        XCTAssertTrue(app.buttons["settings-language"].waitForExistence(timeout: 10))
    }

    func testPlayResumesAPracticeQuestionWithoutASavedReplayFrame() {
        let app = launch("en", ["GT_DEMO_TAB": "play", "GT_DEMO_BRIDGE": "1",
                                "GT_DEMO_REPLAY_BRIDGE": "without-return"])
        let resume = app.buttons["play-replay-resume-review"]
        XCTAssertTrue(resume.waitForExistence(timeout: 15))
        XCTAssertFalse(app.buttons["play-replay-return"].exists)
        resume.tap()
        XCTAssertTrue(app.buttons["course-review-submit"].waitForExistence(timeout: 10))
        app.buttons["course-review-close"].tap()
        XCTAssertTrue(resume.waitForExistence(timeout: 10))
    }

    /// The replay offers the call-price question once that lesson is studied; closing it
    /// lands on the same step, and an interrupted question still finds its way back.
    func testENReplayBridgeReturnsToTheSameStepAfterARelaunch() throws {
        let store = UUID().uuidString
        let app = launch("en", ["GT_DEMO_TAB": "play", "GT_DEMO_PRACTICE": "1", "GT_DEMO_QUICK_REVIEW": "1",
                                "GT_DEMO_BRIDGE": "1", "GT_DEMO_REDUCE_MOTION": "1"], store: store)
        let menu = app.buttons["free-game-menu"]
        XCTAssertTrue(menu.waitForExistence(timeout: 20))
        menu.tap()
        app.buttons["Game review"].tap()
        let scroll = app.scrollViews["quick-game-scroll"]
        XCTAssertTrue(scroll.waitForExistence(timeout: 10))
        let bridge = app.buttons["coach-bridge-call-price"]
        let progress = app.staticTexts["coach-progress"]
        var step: String?
        handLoop: for hand in 1...10 {
            let button = app.buttons["archive-hand-\(hand)"]
            for _ in 0..<25 where !button.isHittable { scroll.swipeUp() }
            button.tap()
            revealHandReviewDetails(in: app).tap()
            XCTAssertTrue(progress.waitForExistence(timeout: 5))
            for _ in 0..<8 {
                if bridge.exists && app.buttons["coach-back"].exists {
                    step = progress.label
                    break handLoop
                }
                guard app.buttons["coach-next"].exists else { break }
                app.buttons["coach-next"].tap()
            }
            app.buttons["coach-close"].tap()
            let closeRecap = app.buttons["free-progress-close"]
            XCTAssertTrue(closeRecap.waitForExistence(timeout: 5))
            closeRecap.tap()
        }
        let saved = try XCTUnwrap(step, "No replay step with a price offered the question")
        XCTAssertFalse(saved.hasPrefix("Step 1 of "), saved)
        revealReplayPractice(bridge, in: app)
        capture(app, "en-bridge-offered")
        bridge.tap()
        let close = app.buttons["course-review-close"]
        XCTAssertTrue(close.waitForExistence(timeout: 10))
        capture(app, "en-bridge-question")
        close.tap()
        XCTAssertTrue(progress.waitForExistence(timeout: 10))
        XCTAssertEqual(progress.label, saved, "Closing the question returns to the same step")

        // Leave through the question, then relaunch: Play offers the way back.
        revealReplayPractice(bridge, in: app)
        bridge.tap()
        XCTAssertTrue(close.waitForExistence(timeout: 10))
        app.terminate()
        let relaunched = launch("en", ["GT_DEMO_TAB": "play"], store: store)
        let back = relaunched.buttons["play-replay-return"]
        XCTAssertTrue(back.waitForExistence(timeout: 15))
        capture(relaunched, "en-play-replay-return")
        back.tap()
        let reopened = relaunched.staticTexts["coach-progress"]
        XCTAssertTrue(reopened.waitForExistence(timeout: 15))
        XCTAssertEqual(reopened.label, saved, "The relaunch reopens the saved step")
        relaunched.buttons["coach-close"].tap()
        relaunched.terminate()
        let afterClose = launch("en", ["GT_DEMO_TAB": "play"], store: store)
        XCTAssertTrue(afterClose.buttons["play-replay-return"].waitForExistence(timeout: 15),
                      "The unfinished question keeps its original frame")
    }
}
