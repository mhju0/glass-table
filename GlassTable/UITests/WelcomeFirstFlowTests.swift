import XCTest
import GlassTableDrills

final class WelcomeFirstFlowTests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    private func app(korean: Bool = false, ax: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-glassTable.language", korean ? "korean" : "english"]
        if ax { app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"] }
        app.launchEnvironment = ["GT_TEST_STORE_ID": UUID().uuidString,
                                 "GT_TEST_FIRST_LESSON": "1", "GT_TEST_FIRST_PLACEMENT": "1"]
        return app
    }

    private func tap(_ id: String, in app: XCUIApplication) {
        let element = app.buttons[id]
        _ = element.waitForExistence(timeout: 5)
        for _ in 0..<10 where !element.exists || !element.isHittable { app.swipeUp() }
        XCTAssertTrue(element.exists, id)
        XCTAssertTrue(element.isHittable, id)
        element.tap()
    }

    private func retrySave(in app: XCUIApplication) {
        let buttons = app.buttons.matching(identifier: "Retry save")
        XCTAssertTrue(buttons.firstMatch.waitForExistence(timeout: 5))
        let matches = buttons.allElementsBoundByIndex
        print("OPENING_RETRY_MATCHES: \(matches.map { "frame=\($0.frame), enabled=\($0.isEnabled), hittable=\($0.isHittable)" })")
        guard let visibleRetry = matches.first(where: { $0.isHittable }) else {
            XCTFail("The visible save notice must offer a hittable Retry control.\n\(app.debugDescription)")
            return
        }
        visibleRetry.tap()
    }

    private func begin(_ app: XCUIApplication) {
        app.launch()
        XCTAssertTrue(app.staticTexts["firstLesson.welcome"].waitForExistence(timeout: 15))
        tap("firstLesson.start", in: app)
        XCTAssertTrue(app.descendants(matching: .any)["firstLesson.teachPair.heading"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["placement.level.newToPoker"].exists)
        tap("firstLesson.next", in: app)
        XCTAssertTrue(app.staticTexts["firstLesson.question"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["firstLesson.help"].exists)
    }

    private func thirdComparison(_ app: XCUIApplication) {
        begin(app)
        tap("firstLesson.choice.\(1 - FirstLesson.requiredComparisons(seed: 0)[0].spot.winner)", in: app)
        XCTAssertTrue(app.descendants(matching: .any)["firstLesson.verdict"].waitForExistence(timeout: 5))
        tap("firstLesson.next", in: app)
        tap("firstLesson.help", in: app)
        XCTAssertTrue(app.descendants(matching: .any)["firstLesson.verdict"].label.contains("together") || app.descendants(matching: .any)["firstLesson.verdict"].label.contains("함께"))
        tap("firstLesson.next", in: app)
        XCTAssertTrue(app.staticTexts["firstLesson.question"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["firstLesson.finish"].exists)
    }

    func testLegacyWelcomeCheckpointAndPreferenceResumeDirectlyWithoutBrandOrQuestion() {
        for rawStep in ["welcome", "checkpoint", "preference"] {
            let app = app()
            app.launchEnvironment["GT_TEST_OPENING_LEGACY_STEP"] = rawStep
            app.launch()
            let ready = rawStep == "welcome" ? "firstLesson.teachPair.heading" : "firstLesson.question"
            XCTAssertTrue(app.staticTexts[ready].waitForExistence(timeout: 15))
            XCTAssertFalse(app.staticTexts["firstLesson.welcome"].exists)
            XCTAssertFalse(app.buttons["firstLesson.preference"].exists)
            XCTAssertFalse(app.buttons["firstLesson.continueGuide"].exists)
            if rawStep != "welcome" {
                tap("firstLesson.previous", in: app)
                XCTAssertTrue(app.staticTexts["firstLesson.question"].waitForExistence(timeout: 5))
                XCTAssertFalse(app.descendants(matching: .any)["firstLesson.verdict"].exists)
                tap("firstLesson.help", in: app)
                XCTAssertTrue(app.descendants(matching: .any)["firstLesson.verdict"].label.contains("together"))
                tap("firstLesson.next", in: app)
                tap("firstLesson.help", in: app)
                tap("firstLesson.next", in: app)
                app.terminate()
                app.launchEnvironment.removeValue(forKey: "GT_TEST_OPENING_LEGACY_STEP")
                app.launch()
                XCTAssertTrue(app.staticTexts["firstLesson.question"].waitForExistence(timeout: 15))
            }
            app.terminate()
        }
    }

    private func verifyPairResumeKeepsBack(startBeforeSkipping: Bool) {
        let app = app()
        app.launch()
        XCTAssertTrue(app.staticTexts["firstLesson.welcome"].waitForExistence(timeout: 15))
        if startBeforeSkipping { tap("firstLesson.start", in: app) }
        tap("firstLesson.skip", in: app)
        XCTAssertTrue(app.buttons["learn-resume-opening"].waitForExistence(timeout: 5))
        app.terminate()
        app.launch()
        tap("learn-resume-opening", in: app)
        XCTAssertTrue(app.staticTexts["firstLesson.teachPair.heading"].waitForExistence(timeout: 5))
        tap("firstLesson.next", in: app)
        XCTAssertTrue(app.staticTexts["firstLesson.question"].waitForExistence(timeout: 5))
        tap("firstLesson.previous", in: app)
        XCTAssertTrue(app.staticTexts["firstLesson.teachPair.heading"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["firstLesson.welcome"].exists)
    }

    func testBrandSkipResumePreservesBackToPairTeaching() {
        verifyPairResumeKeepsBack(startBeforeSkipping: false)
    }

    func testPairTeachingStopResumePreservesBackToPairTeaching() {
        verifyPairResumeKeepsBack(startBeforeSkipping: true)
    }

    func testEnglishDefaultStartsWithTeachingNotPlacement() { begin(app()) }
    func testKoreanAX5DefaultStartsWithTeachingNotPlacement() { begin(app(korean: true, ax: true)) }

    func testSkipRelaunchAndResumeKeepsGuideUnfinished() {
        let app = app()
        thirdComparison(app)
        tap(app.buttons["firstLesson.skip"].exists ? "firstLesson.skip" : "firstLesson.close", in: app)
        XCTAssertTrue(app.buttons["learn-resume-opening"].waitForExistence(timeout: 5))
        app.terminate(); app.launch()
        XCTAssertTrue(app.buttons["learn-resume-opening"].waitForExistence(timeout: 15))
        tap("learn-resume-opening", in: app)
        XCTAssertTrue(app.staticTexts["firstLesson.question"].waitForExistence(timeout: 5))
        tap("firstLesson.previous", in: app)
        XCTAssertFalse(app.descendants(matching: .any)["firstLesson.verdict"].exists)
        tap("firstLesson.help", in: app)
        XCTAssertTrue(app.descendants(matching: .any)["firstLesson.verdict"].label.contains("together"))
        tap("firstLesson.next", in: app)
        for _ in 0..<3 {
            tap("firstLesson.help", in: app)
            tap("firstLesson.next", in: app)
        }
        tap("firstLesson.next", in: app)
        tap("firstLesson.finish", in: app)
        XCTAssertTrue(app.buttons["unit-a-close"].waitForExistence(timeout: 5), "Resume completion opens the promised first unit.")
    }

    /// The last page has a second way on (D89). A quick game opens at once, leaving it lands
    /// on Play, and Learn still offers the hand that was passed over.
    func testLastPageCanStartAQuickGameInstead() {
        let app = app()
        thirdComparison(app)
        for _ in 0..<3 {
            tap("firstLesson.help", in: app)
            tap("firstLesson.next", in: app)
        }
        tap("firstLesson.next", in: app)
        XCTAssertEqual(app.buttons["firstLesson.play"].label, "Play a quick game first")
        tap("firstLesson.play", in: app)
        let tableGuide = app.buttons["free-info-close"]
        if tableGuide.waitForExistence(timeout: 5) { tap("free-info-close", in: app) }
        XCTAssertTrue(app.descendants(matching: .any)["practice-table"].waitForExistence(timeout: 15))
        app.buttons["Close"].firstMatch.tap()
        XCTAssertTrue(app.buttons["play-continue"].waitForExistence(timeout: 10), "The game waits on Play")
        app.tabBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.descendants(matching: .any)["learn-deck"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["learn-resume-opening"].exists, "The guide is finished, not skipped")
    }

    func testWrongAnswerAndBackSurviveInterruption() {
        let app = app()
        begin(app)
        tap("firstLesson.choice.\(1 - FirstLesson.requiredComparisons(seed: 0)[0].spot.winner)", in: app)
        let verdict = app.descendants(matching: .any)["firstLesson.verdict"]
        XCTAssertTrue(verdict.waitForExistence(timeout: 5))
        let label = verdict.label
        app.terminate(); app.launch()
        XCTAssertTrue(verdict.waitForExistence(timeout: 15))
        XCTAssertEqual(verdict.label, label)
        tap("firstLesson.next", in: app)
        tap("firstLesson.previous", in: app)
        XCTAssertTrue(app.staticTexts["firstLesson.question"].waitForExistence(timeout: 5))
        XCTAssertFalse(verdict.exists)
    }

    /// Previous reopens an answered comparison as its question on the same cards, with
    /// nothing picked or marked. A second pick is practice: the first one stays saved
    /// (owner, 2026-10-18).
    func testPreviousReopensAnsweredComparisonUnanswered() {
        let app = app()
        begin(app)
        let heroLabel = app.buttons["firstLesson.choice.0"].label
        let villainLabel = app.buttons["firstLesson.choice.1"].label
        let winner = FirstLesson.requiredComparisons(seed: 0)[0].spot.winner
        tap("firstLesson.choice.\(1 - winner)", in: app)
        let verdict = app.descendants(matching: .any)["firstLesson.verdict"]
        XCTAssertTrue(verdict.waitForExistence(timeout: 5))
        let wrongLabel = verdict.label
        tap("firstLesson.next", in: app)
        XCTAssertTrue(app.staticTexts["Comparison 2/5"].waitForExistence(timeout: 5))
        tap("firstLesson.previous", in: app)

        XCTAssertTrue(app.staticTexts["Comparison 1/5"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["firstLesson.question"].exists)
        XCTAssertFalse(verdict.exists, "Previous shows the question unanswered.")
        XCTAssertEqual(app.buttons["firstLesson.choice.0"].label, heroLabel)
        XCTAssertEqual(app.buttons["firstLesson.choice.1"].label, villainLabel)
        XCTAssertTrue(app.buttons["firstLesson.help"].exists)
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "first-guide-previous-unanswered"
        attachment.lifetime = .keepAlways
        add(attachment)

        tap("firstLesson.choice.\(winner)", in: app)
        XCTAssertTrue(verdict.waitForExistence(timeout: 5))
        XCTAssertTrue(verdict.label.contains("You got it"), verdict.label)
        app.terminate(); app.launch()
        XCTAssertTrue(verdict.waitForExistence(timeout: 15))
        XCTAssertEqual(verdict.label, wrongLabel, "The redo is practice; the first answer stays saved.")
    }

    func testBrandSkipDoesNotCompleteGuide() {
        let app = app()
        app.launch()
        tap("firstLesson.skip", in: app)
        XCTAssertTrue(app.buttons["learn-resume-opening"].waitForExistence(timeout: 5))
        tap("learn-resume-opening", in: app)
        XCTAssertTrue(app.staticTexts["firstLesson.teachPair.heading"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["firstLesson.welcome"].exists)
    }

    func testComparisonsContinueWithoutExperienceQuestionOrMidpointStop() {
        let app = app()
        thirdComparison(app)
        XCTAssertFalse(app.buttons["firstLesson.preference"].exists)
        XCTAssertFalse(app.buttons["firstLesson.stop"].exists)
        XCTAssertFalse(app.buttons["firstLesson.continueGuide"].exists)
        XCTAssertTrue(app.buttons["firstLesson.previous"].exists)
        XCTAssertTrue(app.buttons["firstLesson.skip"].exists)
    }

    func testReplayKeepsPendingGuideAndHasNoPreferenceWrite() {
        let app = app()
        begin(app)
        tap("firstLesson.choice.\(1 - FirstLesson.requiredComparisons(seed: 0)[0].spot.winner)", in: app)
        let verdict = app.descendants(matching: .any)["firstLesson.verdict"]
        XCTAssertTrue(verdict.waitForExistence(timeout: 5))
        let originalVerdict = verdict.label
        let originalReason = app.staticTexts["firstLesson.reason"].label
        tap("firstLesson.next", in: app)
        tap("firstLesson.help", in: app)
        tap("firstLesson.next", in: app)
        tap(app.buttons["firstLesson.skip"].exists ? "firstLesson.skip" : "firstLesson.close", in: app)
        app.tabBars.buttons["Settings"].tap()
        let replay = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Replay the getting started guide")).firstMatch
        XCTAssertTrue(replay.waitForExistence(timeout: 5))
        for _ in 0..<10 where !replay.isHittable { app.swipeUp() }
        replay.tap()
        XCTAssertTrue(app.staticTexts["firstLesson.teachPair.heading"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["firstLesson.start"].exists)
        tap("firstLesson.next", in: app)
        for _ in 0..<2 {
            tap("firstLesson.help", in: app)
            tap("firstLesson.next", in: app)
        }
        XCTAssertTrue(app.staticTexts["firstLesson.question"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["firstLesson.preference"].exists)
        tap("firstLesson.close", in: app)
        app.tabBars.buttons["Learn"].tap()
        tap("learn-resume-opening", in: app)
        XCTAssertTrue(app.staticTexts["firstLesson.question"].waitForExistence(timeout: 5))
        // Back to the first comparison, unanswered; picking again there is practice.
        for _ in 0..<2 { tap("firstLesson.previous", in: app) }
        XCTAssertTrue(app.staticTexts["Comparison 1/5"].waitForExistence(timeout: 5))
        XCTAssertFalse(verdict.exists)
        tap("firstLesson.choice.\(FirstLesson.requiredComparisons(seed: 0)[0].spot.winner)", in: app)
        XCTAssertTrue(verdict.waitForExistence(timeout: 5))
        tap("firstLesson.close", in: app)
        app.terminate(); app.launch()
        tap("learn-resume-opening", in: app)
        XCTAssertTrue(verdict.waitForExistence(timeout: 5))
        XCTAssertEqual(verdict.label, originalVerdict)
        XCTAssertEqual(app.staticTexts["firstLesson.reason"].label, originalReason)
    }

    func testFailedAnswerRetryRestoresRevealAndBack() {
        let app = app()
        app.launchEnvironment["GT_TEST_OPENING_SAVE_FAILURE"] = "answer"
        begin(app)
        tap("firstLesson.choice.\(1 - FirstLesson.requiredComparisons(seed: 0)[0].spot.winner)", in: app)
        XCTAssertTrue(app.staticTexts["Progress was not saved"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.descendants(matching: .any)["firstLesson.verdict"].exists)
        retrySave(in: app)
        let verdict = app.descendants(matching: .any)["firstLesson.verdict"]
        XCTAssertTrue(verdict.waitForExistence(timeout: 5))
        let label = verdict.label
        app.terminate(); app.launch()
        XCTAssertTrue(verdict.waitForExistence(timeout: 15))
        XCTAssertEqual(verdict.label, label)
        tap("firstLesson.next", in: app)
        tap("firstLesson.previous", in: app)
        XCTAssertTrue(app.staticTexts["firstLesson.question"].waitForExistence(timeout: 5))
        XCTAssertFalse(verdict.exists)
    }

    func testFailedChoiceReplacingHelpRetryKeepsCommittedChoice() {
        let app = app()
        begin(app)
        tap("firstLesson.help", in: app)
        tap("firstLesson.previous", in: app)
        app.terminate()
        app.launchEnvironment["GT_TEST_OPENING_SAVE_FAILURE"] = "answer"
        app.launch()
        tap("firstLesson.choice.\(1 - FirstLesson.requiredComparisons(seed: 0)[0].spot.winner)", in: app)
        XCTAssertTrue(app.staticTexts["Progress was not saved"].waitForExistence(timeout: 5))
        retrySave(in: app)
        let verdict = app.descendants(matching: .any)["firstLesson.verdict"]
        XCTAssertTrue(verdict.waitForExistence(timeout: 5))
        XCTAssertFalse(verdict.label.contains("together"))
        let label = verdict.label
        app.terminate(); app.launch()
        XCTAssertTrue(verdict.waitForExistence(timeout: 15))
        XCTAssertEqual(verdict.label, label)
        tap("firstLesson.next", in: app)
        tap("firstLesson.previous", in: app)
        XCTAssertTrue(app.staticTexts["firstLesson.question"].waitForExistence(timeout: 5))
        XCTAssertFalse(verdict.exists)
    }

    func testFailedResumedCompletionRetryOpensPromisedUnitA() { failedCompletion(resumed: true) }
    func testFailedFirstRunCompletionRetryOpensPromisedUnitA() { failedCompletion(resumed: false) }

    private func failedCompletion(resumed: Bool) {
        let app = app()
        app.launchEnvironment["GT_TEST_OPENING_SAVE_FAILURE"] = "completion"
        thirdComparison(app)
        for _ in 0..<3 {
            tap("firstLesson.help", in: app)
            tap("firstLesson.next", in: app)
        }
        tap("firstLesson.next", in: app)
        if resumed {
            tap("firstLesson.skip", in: app)
            tap("learn-resume-opening", in: app)
        }
        tap("firstLesson.finish", in: app)
        XCTAssertTrue(app.staticTexts["Progress was not saved"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["unit-a-close"].exists)
        retrySave(in: app)
        XCTAssertTrue(app.buttons["unit-a-close"].waitForExistence(timeout: 10))
        tap("unit-a-close", in: app)
        app.openStudy()
        XCTAssertTrue(app.buttons["lesson-u1-showdown"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["learn-resume-opening"].exists)
    }

    func testFailedDismissalRetryReachesLearnWithResume() {
        let app = app()
        app.launchEnvironment["GT_TEST_OPENING_SAVE_FAILURE"] = "dismissal"
        thirdComparison(app)
        tap(app.buttons["firstLesson.skip"].exists ? "firstLesson.skip" : "firstLesson.close", in: app)
        XCTAssertTrue(app.staticTexts["Progress was not saved"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["lesson-u1-showdown"].exists)
        retrySave(in: app)
        XCTAssertTrue(app.buttons["learn-resume-opening"].waitForExistence(timeout: 10))
        tap("learn-resume-opening", in: app)
        XCTAssertTrue(app.staticTexts["firstLesson.question"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["firstLesson.finish"].exists)
    }

    func testCorrectAnswerExplainsRealCards() {
        let app = app()
        begin(app)
        tap("firstLesson.choice.\(FirstLesson.requiredComparisons(seed: 0)[0].spot.winner)", in: app)
        let verdict = app.descendants(matching: .any)["firstLesson.verdict"]
        XCTAssertTrue(verdict.waitForExistence(timeout: 5))
        XCTAssertTrue(verdict.label.contains("You got it"))
        XCTAssertTrue(app.staticTexts["firstLesson.reason"].exists)
    }
}
