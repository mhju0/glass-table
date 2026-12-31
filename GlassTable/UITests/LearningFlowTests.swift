// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import XCTest

final class LearningFlowTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testFirstLessonTeachesThenTransfersBeforeOpeningTheCourse() {
        let app = firstLessonApp()
        app.launch()

        func tap(_ id: String) {
            let element = app.buttons[id]
            XCTAssertTrue(element.waitForExistence(timeout: 15), id)
            for _ in 0..<20 where !element.isHittable { app.swipeUp() }
            XCTAssertTrue(element.isHittable, id)
            element.tap()
        }
        XCTAssertTrue(app.staticTexts["firstLesson.welcome"].waitForExistence(timeout: 15))
        tap("firstLesson.start")
        XCTAssertTrue(app.staticTexts["firstLesson.teachPair.heading"].waitForExistence(timeout: 5))
        tap("firstLesson.next")
        for index in 1...5 {
            XCTAssertTrue(app.staticTexts["비교 \(index)/5"].waitForExistence(timeout: 5))
            tap("firstLesson.choice.0")
            XCTAssertTrue(app.descendants(matching: .any)["firstLesson.verdict"].waitForExistence(timeout: 5))
            tap("firstLesson.next")
            if index == 2 {
                XCTAssertFalse(app.buttons["firstLesson.finish"].exists)
            }
        }
        tap("firstLesson.next")
        tap("firstLesson.moreRules")
        for title in ["목표는 팟을 가져가는 거예요", "블라인드를 내고 카드 2장을 받아요",
                      "카드가 나올 때마다 베팅해요", "7장 중 가장 좋은 5장만 써요"] {
            XCTAssertTrue(app.staticTexts[title].waitForExistence(timeout: 5), title)
            tap("firstLesson.next")
        }
        XCTAssertEqual(app.buttons["firstLesson.finish"].label, "한 판 따라가기")
        tap("firstLesson.finish")
        XCTAssertTrue(app.buttons["unit-a-close"].waitForExistence(timeout: 10))
        tap("unit-a-close")

        // The original hand-ranks lesson remains reachable from Learn.
        app.openStudy()
        tap("learn-basics-start")
        XCTAssertTrue(app.descendants(matching: .any)["basics.rank.pair"].waitForExistence(timeout: 10))
        let royal = app.staticTexts.matching(NSPredicate(
            format: "label BEGINSWITH %@", "1, 로열 플러시,"
        )).firstMatch
        XCTAssertTrue(royal.waitForExistence(timeout: 5), "All ten ranks show without a tap.")
        XCTAssertTrue(royal.label.contains("31,000판에 한 번"))
        let basicsNext = app.buttons["basics.next"]
        XCTAssertTrue(basicsNext.waitForExistence(timeout: 5))
        XCTAssertTrue(basicsNext.isHittable)
        let window = app.windows.firstMatch.frame
        XCTAssertGreaterThanOrEqual(basicsNext.frame.minY, window.minY + 60)
        // The panel floats from iOS 26 on. Before, it is attached and its button ends 17 points above the edge.
        var clearance: CGFloat = 16
        if #available(iOS 26, *) { clearance = 20 }
        XCTAssertLessThanOrEqual(basicsNext.frame.maxY, window.maxY - clearance)
        print("BASICS_FIXED_FOOTER: \(basicsNext.frame), window=\(window)")
        basicsNext.tap()
        app.buttons["basics.choice.straight"].tap()
        let basicsVerdict = app.descendants(matching: .any)["basics.verdict"]
        XCTAssertTrue(basicsVerdict.waitForExistence(timeout: 5))
        XCTAssertTrue(basicsVerdict.label.contains("아쉬워요"))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(
            format: "label BEGINSWITH %@", "플러시 쪽이 이겨요."
        )).firstMatch.waitForExistence(timeout: 5))
        app.buttons["basics.check-next"].tap()
        app.buttons["basics.kicker.choice.mine"].tap()
        app.buttons["basics.finish"].tap()
        XCTAssertTrue(app.buttons["guided-hand-invitation-continue"].waitForExistence(timeout: 10))
        app.buttons["guided-hand-invitation-continue"].tap()

        let firstStep = app.descendants(matching: .any)["walkthrough-step-0"]
        XCTAssertTrue(firstStep.waitForExistence(timeout: 10))
        XCTAssertTrue(firstStep.label.contains("누가 이길까요?"))
    }

    func testLearnSuggestsBasicsUntilFinishedAndClosingKeepsIt() {
        let app = firstLessonApp()
        app.launch()
        XCTAssertTrue(app.buttons["firstLesson.skip"].waitForExistence(timeout: 15))
        app.buttons["firstLesson.skip"].tap()

        app.openStudy()
        let start = app.buttons["learn-basics-start"]
        XCTAssertTrue(start.waitForExistence(timeout: 10))
        start.tap()
        XCTAssertTrue(app.staticTexts["족보 순서, 강한 패부터"].waitForExistence(timeout: 5))
        app.buttons["basics.close"].tap()
        XCTAssertTrue(start.waitForExistence(timeout: 5), "Closing early must not mark the lesson finished.")
    }

    func testFirstLessonMarksAWrongPickAndTheRightAnswer() {
        let app = firstLessonApp()
        app.launch()
        XCTAssertTrue(app.buttons["firstLesson.start"].waitForExistence(timeout: 15))
        startWarmUp(in: app)
        // In the first comparison the opponent's pair beats the learner's ace high.
        XCTAssertTrue(firstButton(prefix: "내 카드", in: app).waitForExistence(timeout: 5))
        firstButton(prefix: "내 카드", in: app).tap()

        let verdict = app.descendants(matching: .any)["firstLesson.verdict"]
        XCTAssertTrue(verdict.waitForExistence(timeout: 5))
        XCTAssertTrue(verdict.label.contains("아쉬워요"), verdict.label)
        let picked = app.descendants(matching: .any)["firstLesson.resultHand.0"]
        let winner = app.descendants(matching: .any)["firstLesson.resultHand.1"]
        XCTAssertTrue(picked.descendants(matching: .any).matching(
            NSPredicate(format: "label == %@", "선택한 답, 틀렸어요")).firstMatch.exists)
        XCTAssertTrue(winner.descendants(matching: .any).matching(
            NSPredicate(format: "label == %@", "정답")).firstMatch.exists)
    }

    func testSkippingFirstLessonDoesNotShowItAgain() {
        let app = firstLessonApp()
        let environment = app.launchEnvironment
        app.launch()
        XCTAssertTrue(app.buttons["firstLesson.skip"].waitForExistence(timeout: 15))
        app.buttons["firstLesson.skip"].tap()
        XCTAssertTrue(app.tabBars.buttons["설정"].waitForExistence(timeout: 10))

        app.terminate()
        app.launchEnvironment = environment
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["설정"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["firstLesson.welcome"].exists)
    }

    func testFirstLessonCanBeOpenedAndClosedFromSettings() {
        let app = firstLessonApp()
        app.launch()
        XCTAssertTrue(app.buttons["firstLesson.skip"].waitForExistence(timeout: 15))
        app.buttons["firstLesson.skip"].tap()
        app.tabBars.buttons["설정"].tap()
        let replay = app.buttons.matching(NSPredicate(
            format: "label CONTAINS %@", "시작 안내 다시 보기"
        )).firstMatch
        XCTAssertTrue(replay.waitForExistence(timeout: 5))
        replay.tap()
        // A replay opens on the first teaching page, without the brand screen.
        XCTAssertTrue(app.staticTexts["firstLesson.teachPair.heading"].waitForExistence(timeout: 5))
        app.buttons["firstLesson.close"].tap()
        XCTAssertTrue(replay.waitForExistence(timeout: 5))
    }

    func testInterruptedFirstLessonResumesWithoutRecordingAnAnswer() {
        let app = firstLessonApp()
        let environment = app.launchEnvironment
        app.launch()
        XCTAssertTrue(app.buttons["firstLesson.start"].waitForExistence(timeout: 15))
        startWarmUp(in: app)
        XCTAssertTrue(firstButton(prefix: "내 카드", in: app).waitForExistence(timeout: 5))
        firstButton(prefix: "내 카드", in: app).tap()
        XCTAssertTrue(app.descendants(matching: .any)["firstLesson.verdict"].waitForExistence(timeout: 5))
        app.terminate()

        app.launchEnvironment = environment
        app.launch()
        XCTAssertTrue(app.staticTexts["비교 1/5"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["firstLesson.welcome"].exists)
        app.buttons["firstLesson.skip"].tap()
        app.openActivity()
        app.buttons["records-details"].tap()
        let empty = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "아직 기록이 없어요")).firstMatch
        for _ in 0..<12 where !empty.exists { app.swipeUp() }
        XCTAssertTrue(empty.waitForExistence(timeout: 10))
    }

    func testGuidePagesAreReadableWithoutAnsweringAQuiz() {
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR", "-glassTable.language", "korean"]
        app.launchEnvironment = ["GT_TEST_STORE_ID": UUID().uuidString, "GT_TEST_FIRST_LESSON": "0",
                                 "GT_DEMO_SETTINGS": "1", "GT_DEMO_GUIDE": "1",
                                 "GT_DEMO_GUIDE_PAGE": "1"]
        app.launch()
        XCTAssertTrue(app.staticTexts["guide-topic-steps"].waitForExistence(timeout: 15))
        let next = app.buttons["guide-next"]
        XCTAssertTrue(next.isEnabled)
        next.tap()
        XCTAssertTrue(app.staticTexts["guide-topic-passing"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["guide-previous"].isEnabled)
    }

    /// A sheet would close on a downward swipe and leave the tabs peeking above it;
    /// every activity entry is full screen and leaves only through its Close control.
    func testActivitiesOpenFullScreenAndCloseOnlyFromClose() {
        for entry in [["GT_DEMO_NODE": "u2-potOdds"], ["GT_DEMO_FREEPLAY": "1"], ["GT_DEMO_REVIEW": "1"]] {
            let app = XCUIApplication()
            app.launchArguments += ["-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR", "-glassTable.language", "korean"]
            app.launchEnvironment = entry.merging(["GT_TEST_STORE_ID": UUID().uuidString,
                                                   "GT_TEST_FIRST_LESSON": "0"]) { current, _ in current }
            app.launch()
            let close = app.buttons["닫기"]
            XCTAssertTrue(close.waitForExistence(timeout: 15), "\(entry)")
            let top = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.08))
            top.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95)))
            XCTAssertTrue(close.waitForExistence(timeout: 3) && close.isHittable,
                          "A downward swipe must not dismiss \(entry)")
            XCTAssertFalse(app.tabBars.buttons["배우기"].isHittable, "\(entry) must cover the tabs")
            close.tap()
            XCTAssertTrue(app.tabBars.buttons["배우기"].waitForExistence(timeout: 5))
            XCTAssertTrue(app.tabBars.buttons["배우기"].isHittable, "\(entry) must close from Close")
            app.terminate()
        }
    }

    func testIndependentLessonReachesSummaryAfterThreeAnswers() {
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR", "-glassTable.language", "korean"]
        app.launchEnvironment = ["GT_DEMO_SEED": "1", "GT_DEMO_NODE": "u2-potOdds", "GT_DEMO_RATING_REGION": "USA"]
        app.launch()
        for number in 1...3 {
            XCTAssertTrue(app.staticTexts["\(number)/3"].waitForExistence(timeout: 10))
            let submit = app.firstLessonChoice
            XCTAssertTrue(submit.waitForExistence(timeout: 5))
            submit.tap()
            let next = app.buttons["다음 문제"]
            XCTAssertTrue(next.waitForExistence(timeout: 5))
            next.tap()
        }
        XCTAssertTrue(app.buttons["완료"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["다음 문제"].exists)
    }

    /// Owner, 2026-10-14: a run under the pass mark offers a retry, and the retry starts
    /// a new run of the same lesson at its first question.
    func testLessonUnderThePassMarkRetriesFromTheFirstQuestion() {
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR", "-glassTable.language", "korean"]
        app.launchEnvironment = ["GT_DEMO_SEED": "1", "GT_DEMO_NODE": "u2-potOdds", "GT_DEMO_RATING_REGION": "USA"]
        app.launch()
        for number in 1...3 {
            XCTAssertTrue(app.staticTexts["\(number)/3"].waitForExistence(timeout: 10))
            // On this seeded run the first choice is right, so the last one misses.
            XCTAssertTrue(app.firstLessonChoice.waitForExistence(timeout: 5))
            app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "lesson-choice-"))
                .allElementsBoundByIndex.last?.tap()
            let next = app.buttons["다음 문제"]
            XCTAssertTrue(next.waitForExistence(timeout: 5))
            next.tap()
        }
        // The demo state passed this lesson before, so a miss keeps that pass.
        XCTAssertTrue(app.staticTexts["이번에는 통과하지 못했어요"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["summary-next-lesson"].exists)
        let retry = app.buttons["summary-retry"]
        XCTAssertTrue(retry.waitForExistence(timeout: 5))
        for _ in 0..<6 where !retry.isHittable { app.swipeUp() }
        retry.tap()
        // After rough runs the first question can carry the hint and say so instead.
        let firstQuestion = app.staticTexts.matching(NSPredicate(format: "label IN %@",
                                                                 ["1/3", "힌트와 함께 한 번 더"])).firstMatch
        XCTAssertTrue(firstQuestion.waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["summary-retry"].exists)
    }

    func testPotMathTableRequiresTheFullReplayThenRevealsOptionalArithmetic() {
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR", "-glassTable.language", "korean"]
        app.launchEnvironment = ["GT_TEST_STORE_ID": UUID().uuidString,
                                 "GT_DEMO_SEED": "1",
                                 "GT_DEMO_NODE": "u1-potMath",
                                 "GT_DEMO_POT_STATE": "question",
                                 "GT_DEMO_POT_PLAYERS": "4"]
        app.launch()

        let table = app.descendants(matching: .any)["pot-table-replay"]
        XCTAssertTrue(table.waitForExistence(timeout: 15))
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(
            format: "label CONTAINS %@", "플레이어 A"
        )).firstMatch.exists)
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(
            format: "label CONTAINS %@", "플레이어 B"
        )).firstMatch.exists)
        app.buttons["이전 행동"].tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(
            format: "label CONTAINS %@", "총"
        )).firstMatch.exists,
                      "The active seat should distinguish a raise target from chips added now.")
        let choices = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@", "pot-answer-"
        ))
        XCTAssertEqual(choices.count, 3)
        XCTAssertFalse(choices.firstMatch.isEnabled)
        XCTAssertTrue(app.staticTexts["마지막 행동까지 넘기면 답을 고를 수 있어요."].exists)
        app.buttons["다음 행동"].tap()
        XCTAssertTrue(choices.firstMatch.isEnabled)
        choices.firstMatch.tap()

        let calculation = potCalculationDisclosure(in: app)
        XCTAssertTrue(calculation.waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(
            format: "label CONTAINS %@", "블라인드: 1 + 2"
        )).firstMatch.exists)
        calculation.tap()

        let arithmetic = app.staticTexts.matching(NSPredicate(
            format: "label CONTAINS %@ AND label CONTAINS %@",
            "블라인드: 1 + 2 = 3칩", "플레이어 A 레이즈:"
        )).firstMatch
        XCTAssertTrue(arithmetic.waitForExistence(timeout: 5))
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = "pot-math-stepwise-reveal"
        attachment.lifetime = .keepAlways
        add(attachment)
        XCTAssertTrue(app.buttons["다음 문제"].waitForExistence(timeout: 5))
    }

    func testPotMathFirstEntryExplainsWhyHowAndBlindRoles() {
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR", "-glassTable.language", "korean"]
        app.launchEnvironment = ["GT_TEST_STORE_ID": UUID().uuidString,
                                 "GT_DEMO_SEED": "1",
                                 "GT_DEMO_NODE": "u1-potMath",
                                 "GT_DEMO_POT_STATE": "intro",
                                 "GT_DEMO_POT_PLAYERS": "3"]
        app.launch()

        XCTAssertTrue(app.descendants(matching: .any)["pot-math-intro"]
            .waitForExistence(timeout: 15))
        XCTAssertTrue(app.staticTexts["왜 배우나요?"].exists)
        XCTAssertTrue(app.staticTexts["어떻게 푸나요?"].exists)
        XCTAssertTrue(app.staticTexts["스몰 블라인드와 빅 블라인드"].exists)
        app.buttons["문제 풀기"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["pot-table-replay"]
            .waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@", "pot-answer-"
        )).firstMatch.isEnabled,
                       "The first entry begins at the blind posts instead of exposing the final state.")
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(
            format: "label CONTAINS %@", "1칩 먼저 내요"
        )).firstMatch.exists)
    }

    func testPotMathAX5CanReachChoiceRevealAndNextAction() {
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR", "-glassTable.language", "korean"]
        app.launchArguments += ["-UIPreferredContentSizeCategoryName",
                               "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launchEnvironment = ["GT_TEST_STORE_ID": UUID().uuidString,
                                 "GT_DEMO_SEED": "1",
                                 "GT_DEMO_NODE": "u1-potMath",
                                 "GT_DEMO_POT_STATE": "question",
                                 "GT_DEMO_POT_PLAYERS": "4"]
        app.launch()

        XCTAssertTrue(app.descendants(matching: .any)["pot-table-replay"]
            .waitForExistence(timeout: 15))
        let choice = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@", "pot-answer-"
        )).firstMatch
        XCTAssertTrue(choice.waitForExistence(timeout: 5))
        for _ in 0..<8 where !choice.isHittable { app.swipeUp() }
        XCTAssertTrue(choice.isHittable, "AX5 must be able to scroll from the full seat list to an answer.")
        choice.tap()

        let calculation = potCalculationDisclosure(in: app)
        for _ in 0..<8 where !calculation.isHittable { app.swipeUp() }
        XCTAssertTrue(calculation.isHittable)
        calculation.tap()

        let arithmetic = app.staticTexts.matching(NSPredicate(
            format: "label CONTAINS %@", "블라인드: 1 + 2 = 3칩"
        )).firstMatch
        XCTAssertTrue(arithmetic.waitForExistence(timeout: 5))
        let next = app.buttons["다음 문제"]
        for _ in 0..<8 where !next.isHittable { app.swipeUp() }
        XCTAssertTrue(next.isHittable, "The expanded arithmetic must not trap the next action below the viewport.")
    }

    /// Pot-math choices live in the bottom answer sheet, below the replay, like every
    /// other question.
    func testPotMathChoicesSitInTheBottomSheet() {
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR", "-glassTable.language", "korean"]
        app.launchEnvironment = ["GT_TEST_STORE_ID": UUID().uuidString,
                                 "GT_DEMO_SEED": "1",
                                 "GT_DEMO_NODE": "u1-potMath",
                                 "GT_DEMO_POT_STATE": "question"]
        app.launch()
        let sheet = app.descendants(matching: .any)["answer-sheet"]
        XCTAssertTrue(sheet.waitForExistence(timeout: 15))
        let choice = sheet.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@", "pot-answer-"
        )).firstMatch
        XCTAssertTrue(choice.exists, "Choices belong to the answer sheet")
        XCTAssertTrue(choice.isHittable)
        XCTAssertGreaterThan(choice.frame.minY, app.windows.firstMatch.frame.height * 0.6)
    }

    /// The answer sheet ends where the system's sheets do: on iOS 26 it floats just above
    /// the screen's bottom edge, with no dead band between the last choice and the home
    /// indicator.
    func testAnswerSheetLeavesNoDeadBandUnderTheLastChoice() throws {
        guard #available(iOS 26.0, *) else { throw XCTSkip("Pre-26 sheets stay attached") }
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR", "-glassTable.language", "korean"]
        app.launchEnvironment = ["GT_TEST_STORE_ID": UUID().uuidString,
                                 "GT_DEMO_SEED": "1",
                                 "GT_DEMO_NODE": "u1-potMath",
                                 "GT_DEMO_POT_STATE": "question"]
        app.launch()
        let sheet = app.descendants(matching: .any)["answer-sheet"]
        XCTAssertTrue(sheet.waitForExistence(timeout: 15))
        let choices = sheet.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@", "pot-answer-"
        )).allElementsBoundByIndex
        let lastChoiceBottom = try XCTUnwrap(choices.map(\.frame.maxY).max())
        let screenBottom = app.windows.firstMatch.frame.maxY
        XCTAssertLessThanOrEqual(screenBottom - lastChoiceBottom, 40,
                                 "A floating sheet keeps 8 pt margin + 20 pt padding under its content")
    }

    func testLessonTitleAlignsWithCloseAndClearsTheProgressStrip() {
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR", "-glassTable.language", "korean"]
        app.launchEnvironment = ["GT_TEST_STORE_ID": UUID().uuidString,
                                 "GT_DEMO_SEED": "1",
                                 "GT_DEMO_NODE": "u1-potMath",
                                 "GT_DEMO_POT_STATE": "question"]
        app.launch()
        let title = app.staticTexts["팟에 든 칩 세기"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 15))
        let close = app.buttons["닫기"].firstMatch
        XCTAssertTrue(close.exists)
        // The 44 pt target reaches 2 pt past the edge the 40 pt tile and the title share.
        XCTAssertEqual(title.frame.minX - close.frame.minX, 2, accuracy: 1,
                       "The close tile lines up with the title's left edge")
        // The 6 pt chrome gap, the 20 pt progress row and a 10 pt row gap come before the title (F08).
        XCTAssertEqual(title.frame.minY - close.frame.maxY, 36, accuracy: 3,
                       "The title clears the progress strip below the close tile")
    }

    func testPotMathKeepsItsInstructionAndHeightAtTheLastAction() {
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR", "-glassTable.language", "korean"]
        app.launchEnvironment = ["GT_TEST_STORE_ID": UUID().uuidString,
                                 "GT_DEMO_SEED": "1",
                                 "GT_DEMO_NODE": "u1-potMath",
                                 "GT_DEMO_POT_STATE": "question"]
        app.launch()
        let sheet = app.descendants(matching: .any)["answer-sheet"]
        XCTAssertTrue(sheet.waitForExistence(timeout: 15))
        let height = sheet.frame.height
        let next = app.buttons["다음 행동"]
        for _ in 0..<12 where next.exists && next.isEnabled { next.tap() }
        XCTAssertFalse(next.exists && next.isEnabled, "Stepped to the last action")
        XCTAssertTrue(app.staticTexts["이제 답을 고를 수 있어요."].exists,
                      "The instruction line unlocks in place at the last action")
        XCTAssertEqual(sheet.frame.height, height, accuracy: 1)
    }

    func testLessonHelpOpensInPlaceFromOneControl() {
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR", "-glassTable.language", "korean"]
        app.launchEnvironment = ["GT_TEST_STORE_ID": UUID().uuidString,
                                 "GT_DEMO_NODE": "u1-showdown",
                                 "GT_DEMO_STAGE": "together"]
        app.launch()
        let row = app.buttons["푸는 방법"]
        XCTAssertTrue(row.waitForExistence(timeout: 15))
        XCTAssertFalse(app.buttons["힌트"].exists, "The pill duplicated the row")
        row.tap()
        let cue = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "각자 가장 좋은 5장을 만들고")).firstMatch
        XCTAssertTrue(cue.waitForExistence(timeout: 5))
        XCTAssertFalse(app.descendants(matching: .any)["guided-hint"].firstMatch.exists)
        XCTAssertFalse(app.buttons["힌트 닫기"].exists, "The row itself is the only way to close it")
        attachLearning(app, name: "help-row-open")
        row.tap()
        XCTAssertFalse(cue.waitForExistence(timeout: 2))
    }

    func testOpponentDetailShowsPlainHabitsFirstAndPokerTermsOnRequest() {
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR", "-glassTable.language", "korean"]
        app.launchEnvironment = ["GT_TEST_STORE_ID": UUID().uuidString,
                                 "GT_DEMO_TAB": "play", "GT_DEMO_PLAY_SETUP": "1",
                                 "GT_DEMO_OPPONENT": "tag"]
        app.launch()
        XCTAssertTrue(app.staticTexts["opponent-plain-habits"].waitForExistence(timeout: 15), "Plain words come first")
        let toggle = app.buttons["opponent-terms"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        let terms = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "VPIP")).firstMatch
        XCTAssertFalse(terms.exists, "The abbreviations stay folded until asked for")
        toggle.tap()
        XCTAssertTrue(terms.waitForExistence(timeout: 5), "VPIP and PFR show after one tap")
        XCTAssertTrue(app.buttons["스타일 목록"].exists, "Pushed from the style list, the leading edge steps back")
    }

    func testPotMathChoiceCommitsExactlyOnceBeforeNext() {
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR", "-glassTable.language", "korean"]
        let storeID = UUID().uuidString
        app.launchEnvironment = ["GT_TEST_STORE_ID": storeID,
                                 "GT_DEMO_SEED": "1",
                                 "GT_DEMO_NODE": "u1-potMath",
                                 "GT_DEMO_POT_STATE": "question"]
        app.launch()
        let choice = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@", "pot-answer-"
        )).firstMatch
        XCTAssertTrue(choice.waitForExistence(timeout: 15))
        choice.tap()
        XCTAssertTrue(app.buttons["다음 문제"].waitForExistence(timeout: 5))

        app.terminate()
        app.launchArguments = ["-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR", "-glassTable.language", "korean"]
        app.launchEnvironment = ["GT_TEST_STORE_ID": storeID, "GT_DEMO_TAB": "records"]
        app.launch()
        app.buttons["records-details"].tap()
        let record = recordedLearningRow("팟에 든 칩 세기", in: app)
        XCTAssertTrue(record.label.contains("17문제"), record.label)
        print("POT_MATH_PERSISTED_RECORD: \(record.label)")
    }

    /// Numeric seat totals require explicit consent; the restored answer stays recorded.
    func testPotTotalsHelpAsksFirstAndMarksTheAnswer() {
        let app = XCUIApplication()
        let arguments = ["-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR", "-glassTable.language", "korean"]
        app.launchArguments += arguments
        let environment = ["GT_TEST_STORE_ID": UUID().uuidString,
                           "GT_DEMO_SEED": "1",
                           "GT_DEMO_NODE": "u1-potMath",
                           "GT_DEMO_POT_STATE": "question"]
        app.launchEnvironment = environment
        app.launch()
        let genericPaidMentions = app.descendants(matching: .any).matching(NSPredicate(
            format: "label CONTAINS %@", "낸 칩"
        )).allElementsBoundByIndex.map(\.label)
        print("POT_INITIAL_PAID_MENTIONS: \(genericPaidMentions)")
        let paid = app.descendants(matching: .any).matching(NSPredicate(
            format: "label MATCHES %@", ".*낸 칩 [0-9]+.*"
        )).firstMatch
        let showTotals = app.buttons["pot-show-totals"]
        XCTAssertTrue(showTotals.waitForExistence(timeout: 15))
        XCTAssertFalse(paid.exists)

        showTotals.tap()
        let alert = app.alerts["합계를 볼까요?"]
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        alert.buttons["직접 세기"].tap()
        XCTAssertFalse(paid.exists, "Declining keeps the totals hidden")

        showTotals.tap()
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        alert.buttons["합계 보기"].tap()
        XCTAssertTrue(paid.waitForExistence(timeout: 5))
        XCTAssertFalse(showTotals.exists)

        let choice = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@", "pot-answer-"
        )).firstMatch
        choice.tap()
        XCTAssertTrue(app.buttons["다음 문제"].waitForExistence(timeout: 5))

        app.terminate()
        app.launchArguments = arguments
        app.launchEnvironment = ["GT_TEST_STORE_ID": environment["GT_TEST_STORE_ID"]!,
                                 "GT_TEST_FIRST_LESSON": "0"]
        app.launch()
        app.openStudy()
        let resume = app.buttons["learn-continue"]
        XCTAssertTrue(resume.waitForExistence(timeout: 15))
        resume.tap()
        XCTAssertTrue(app.buttons["다음 문제"].waitForExistence(timeout: 15))
    }

    /// Every graded question can reopen its skill's explanation, with the approved
    /// position rule and a worked example on a different spot.
    func testGradedQuestionReopensTheExplanationWithItsExample() {
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR", "-glassTable.language", "korean"]
        app.launchEnvironment = ["GT_TEST_STORE_ID": UUID().uuidString,
                                 "GT_DEMO_SEED": "1",
                                 "GT_DEMO_NODE": "u1-position"]
        app.launch()
        let explain = app.buttons["drill-explain"]
        XCTAssertTrue(explain.waitForExistence(timeout: 15))
        explain.tap()
        XCTAssertTrue(app.staticTexts["누가 먼저 행동할까요?"].waitForExistence(timeout: 5))
        let rule = app.descendants(matching: .any)["explain-rule-example"]
        XCTAssertTrue(rule.exists)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(
            format: "label BEGINSWITH %@", "공용 카드가 나오기 전에는 빅 블라인드가 마지막에 행동해요."
        )).firstMatch.exists)
        XCTAssertFalse(app.buttons["explain-example"].exists, "The example is on the page, not a second step")
    }

    /// At the largest text the seats are listed one per line, before and after the answer.
    func testPositionSeatsStayListedThroughTheAnswerAtTheLargestText() {
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR", "-glassTable.language", "korean",
                                "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launchEnvironment = ["GT_TEST_STORE_ID": UUID().uuidString,
                                 "GT_DEMO_SEED": "1",
                                 "GT_DEMO_NODE": "u1-position"]
        app.launch()
        let seats = app.descendants(matching: .any)["position-boxed-loop"].firstMatch
        XCTAssertTrue(seats.waitForExistence(timeout: 15))
        let choice = app.buttons.matching(NSPredicate(format: "label MATCHES %@ OR identifier BEGINSWITH %@",
                                                       "[0-9]", "position-choice-")).firstMatch
        for _ in 0..<12 where !choice.isHittable { app.swipeUp() }
        choice.tap()
        XCTAssertTrue(app.buttons["다음 문제"].waitForExistence(timeout: 5))
        XCTAssertTrue(seats.exists, "The seat list stays with the answer")
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.lifetime = .keepAlways
        add(shot)
    }

    /// Changing the language mid-example returns to the same step, not the start.
    /// The saved preference can be either language from an earlier run, so the test
    /// switches to whichever one is not current.
    func testLanguageSwitchKeepsTheWorkedExampleStep() {
        let app = XCUIApplication()
        // No language launch argument: it would pin the preference against the switch.
        app.launchArguments += ["-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR"]
        app.launchEnvironment = ["GT_TEST_STORE_ID": UUID().uuidString,
                                 "GT_TEST_FIRST_LESSON": "0",
                                 "GT_DEMO_NODE": "u1-showdown",
                                 "GT_DEMO_BEAT": "0"]
        app.launch()
        func button(_ ko: String, _ en: String) -> XCUIElement {
            app.buttons.matching(NSPredicate(format: "label IN %@", [ko, en])).firstMatch
        }
        XCTAssertTrue(app.descendants(matching: .any)["walkthrough-step-0"]
            .waitForExistence(timeout: 15))
        button("다음", "Next").tap()
        XCTAssertTrue(app.descendants(matching: .any)["walkthrough-step-1"]
            .waitForExistence(timeout: 5))
        // Relaunch without the demo hook, which would reopen step 0 on every appear.
        let storeID = app.launchEnvironment["GT_TEST_STORE_ID"]!
        app.terminate()
        app.launchEnvironment = ["GT_TEST_STORE_ID": storeID, "GT_TEST_FIRST_LESSON": "0"]
        app.launch()
        let tabs = app.tabBars.buttons
        XCTAssertTrue(tabs.element(boundBy: 2).waitForExistence(timeout: 15))
        tabs.element(boundBy: 2).tap()
        let wasKorean = tabs["설정"].exists
        let languagePicker = app.buttons["settings-language"]
        for _ in 0..<12 where !languagePicker.isHittable { app.swipeUp() }
        languagePicker.tap()
        app.buttons[wasKorean ? "language-english" : "language-korean"].tap()
        XCTAssertTrue(tabs[wasKorean ? "Learn" : "배우기"].waitForExistence(timeout: 5))
        tabs.element(boundBy: 0).tap()
        app.openStudy()
        let resume = app.buttons["learn-continue"]
        XCTAssertTrue(resume.waitForExistence(timeout: 5))
        resume.tap()
        XCTAssertTrue(app.descendants(matching: .any)["walkthrough-step-1"]
            .waitForExistence(timeout: 5), "The example must not restart after a language change")

        // Leave the shared preference in English, where other suites expect it.
        if !wasKorean {
            button("닫기", "Close").tap()
            tabs.element(boundBy: 2).tap()
            for _ in 0..<12 where !languagePicker.isHittable { app.swipeUp() }
            languagePicker.tap()
            app.buttons["language-english"].tap()
            XCTAssertTrue(tabs["Learn"].waitForExistence(timeout: 5))
        }
    }

    func testDueReviewIsFiniteAndMovesBetweenConcepts() {
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR", "-glassTable.language", "korean"]
        app.launchEnvironment = ["GT_DEMO_SEED": "1", "GT_DEMO_REVIEW": "1", "GT_DEMO_RATING_REGION": "USA"]
        app.launch()
        XCTAssertTrue(app.staticTexts["복습 1/2"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.firstLessonChoice.waitForExistence(timeout: 5))
        app.firstLessonChoice.tap()
        let next = app.buttons["다음 문제"]
        XCTAssertTrue(next.waitForExistence(timeout: 5))
        next.tap()
        XCTAssertTrue(app.staticTexts["복습 2/2"].waitForExistence(timeout: 5))
        let positionChoice = app.buttons.matching(NSPredicate(
            format: "label MATCHES %@ OR identifier BEGINSWITH %@", "[0-9]", "position-choice-"
        )).firstMatch
        XCTAssertTrue(positionChoice.waitForExistence(timeout: 5))
        positionChoice.tap()
        XCTAssertTrue(next.waitForExistence(timeout: 5))
        next.tap()
        XCTAssertTrue(app.buttons["배우기로 돌아가기"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["복습 3/2"].exists)
    }

    func testHeadsUpExerciseKeepsPublishedPolicyAndChartGrading() {
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR", "-glassTable.language", "korean"]
        // A Korean region opens with the rating notice, and a tap in its last moment hits the notice.
        app.launchEnvironment = ["GT_DEMO_TABLE": "tag", "GT_DEMO_RATING_REGION": "USA"]
        app.launch()
        XCTAssertTrue(app.buttons["table-fold"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(
            format: "label CONTAINS %@", "시작 패는 앱 차트와 비교해요"
        )).firstMatch.exists)
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(
            format: "label CONTAINS %@", "필요 에퀴티"
        )).firstMatch.exists)
        let policy = app.buttons["table-policy"]
        XCTAssertTrue(policy.waitForExistence(timeout: 5))
        policy.tap()
        XCTAssertTrue(app.staticTexts["이 상대의 플레이 규칙"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["table-policy-range-summary"].exists)
        XCTAssertTrue(app.staticTexts["포스트플랍 기본 · 상대가 먼저 행동할 때"].exists)
        app.buttons["닫기"].tap()
        let fold = app.buttons["table-fold"]
        XCTAssertTrue(fold.waitForExistence(timeout: 10))
        fold.tap()
        XCTAssertTrue(app.descendants(matching: .any)["table-verdict"].waitForExistence(timeout: 5))
        app.buttons["table-continue"].tap()
        XCTAssertTrue(app.buttons["다음 핸드"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["table-review-decisions"].exists || app.descendants(matching: .any)["table-review-decisions"].exists)
        XCTAssertFalse(app.buttons["핸드 시작"].exists)
    }

    func testDefendRevealShowsTheSelectedHandBeforeTheFullChart() {
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR", "-glassTable.language", "korean"]
        app.launchEnvironment = ["GT_TEST_STORE_ID": UUID().uuidString,
                                 "GT_DEMO_NODE": "u8-defend",
                                 "GT_DEMO_REVEAL": "1"]
        app.launch()

        let evidence = app.descendants(matching: .any)["defend-selected-evidence"]
        XCTAssertTrue(evidence.waitForExistence(timeout: 15))
        XCTAssertTrue(evidence.isHittable,
                      "The selected hand and action should lead the reveal at normal text size.")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(
            format: "label IN %@", ["차트와 일치해요", "차트와 달라요"]
        )).firstMatch.exists)
        XCTAssertFalse(app.staticTexts["근접"].exists,
                       "Chart adjacency may affect progression internally, but must not imply low EV cost.")
    }

    func testCountDrillRequiresAnIntentionalNumberIncludingZero() {
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR", "-glassTable.language", "korean"]
        // Typed entry is the top level's input; below it the question offers choices.
        app.launchEnvironment = ["GT_TEST_STORE_ID": UUID().uuidString,
                                 "GT_DEMO_LEVEL": "playRegularly",
                                 "GT_DEMO_NODE": "u1-combos"]
        app.launch()

        let submit = app.buttons["확인"]
        XCTAssertTrue(submit.waitForExistence(timeout: 15))
        XCTAssertFalse(submit.isEnabled)
        XCTAssertFalse(app.staticTexts["8콤보"].exists)
        app.buttons["답 입력"].tap()
        app.buttons["숫자 1"].tap()
        app.buttons["숫자 2"].tap()
        XCTAssertTrue(app.staticTexts["12콤보"].exists)
        app.buttons["마지막 숫자 지우기"].tap()
        app.buttons["마지막 숫자 지우기"].tap()
        XCTAssertTrue(app.staticTexts["숫자를 입력하세요"].exists)
        app.buttons["숫자 0"].tap()
        app.buttons["입력 완료"].tap()
        XCTAssertTrue(app.buttons["확인"].isEnabled)
        submit.tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(
            format: "label CONTAINS %@", "선택한 답: 0콤보"
        )).firstMatch.waitForExistence(timeout: 5))
        app.buttons["다음 문제"].tap()
        XCTAssertTrue(app.buttons["답 입력"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["확인"].isEnabled)
    }

    func testOutsHeroCardsAreFullyVisibleBeforeOpeningNumberEntry() {
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR", "-glassTable.language", "korean"]
        app.launchEnvironment = ["GT_TEST_STORE_ID": UUID().uuidString,
                                 "GT_DEMO_NODE": "u2-outs"]
        app.launch()

        let hero = app.descendants(matching: .any)["three-region-hero-cards"]
        let question = app.staticTexts["내가 이기는 리버 카드는 몇 장인가요?"]
        XCTAssertTrue(hero.waitForExistence(timeout: 15))
        XCTAssertTrue(question.waitForExistence(timeout: 5))
        XCTAssertLessThanOrEqual(hero.frame.maxY, question.frame.minY,
                                 "The collapsed number input must leave both hero cards fully above the action sheet.")
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = "outs-collapsed-count-entry-hero-cards-visible"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testCourseLeadsAndLatePracticeNodeRemainsReachable() {
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR", "-glassTable.language", "korean"]
        app.launchEnvironment = ["GT_TEST_STORE_ID": UUID().uuidString,
                                 "GT_DEMO_TAB": "learn",
                                 "GT_TEST_FIRST_LESSON": "0",
                                 "GT_TEST_PATH_CURRENT_NODE": "u8-defend"]
        app.launch()

        let core = app.learnDeck
        XCTAssertTrue(core.waitForExistence(timeout: 15))
        XCTAssertTrue(core.isHittable)
        app.tabBars.buttons["플레이"].tap()
        app.tabBars.buttons["배우기"].tap()
        XCTAssertTrue(core.isHittable, "Returning to Learn should keep the core course in view.")

        app.openStudy()
        let node = app.buttons["lesson-u8-defend"]
        for _ in 0..<16 where !node.isHittable { app.swipeUp() }
        XCTAssertTrue(node.isHittable, "The late lesson remains accessible through Other practice.")
        node.tap()
        XCTAssertTrue(app.descendants(matching: .any)["walkthrough-step-0"].waitForExistence(timeout: 10))
    }

    func testExactAnswerSurvivesRelaunchBeforeNext() {
        verifyCommittedAnswer(node: "u2-potOdds", title: "언제 콜할 만할까요?", submit: nil)
    }

    func testIntervalAnswerSurvivesRelaunchBeforeNext() {
        verifyCommittedAnswer(node: "u2-equitySense", title: "끝까지 가면 이길 가능성", submit: nil)
    }

    func testEVDecisionSurvivesRelaunchBeforeNext() {
        verifyCommittedAnswer(node: "u6-evLoss", title: "더 나은 선택과의 차이", submit: "폴드")
    }

    func testGuidedAnswerDoesNotCreateAssessedProgress() {
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR", "-glassTable.language", "korean"]
        let storeID = UUID().uuidString
        app.launchEnvironment = ["GT_TEST_STORE_ID": storeID, "GT_DEMO_NODE": "u2-potOdds",
                                 "GT_DEMO_STAGE": "together"]
        app.launch()
        XCTAssertTrue(app.firstLessonChoice.waitForExistence(timeout: 10))
        app.firstLessonChoice.tap()
        XCTAssertTrue(app.buttons["다음 문제"].waitForExistence(timeout: 5))
        app.terminate()
        app.launchEnvironment = ["GT_TEST_STORE_ID": storeID, "GT_DEMO_TAB": "records"]
        app.launch()
        app.buttons["records-details"].tap()
        let empty = app.staticTexts["아직 기록이 없어요. 한 문제를 풀면 답변 수와 다음 복습 시점을 여기에서 확인할 수 있어요."]
        for _ in 0..<12 where !empty.exists { app.swipeUp() }
        XCTAssertTrue(empty.waitForExistence(timeout: 10))
    }

    func testNextDoesNotDoubleRecordAndNextQuestionStillCounts() {
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR", "-glassTable.language", "korean"]
        let storeID = UUID().uuidString
        app.launchEnvironment = ["GT_TEST_STORE_ID": storeID, "GT_DEMO_NODE": "u2-potOdds"]
        app.launch()
        XCTAssertTrue(app.firstLessonChoice.waitForExistence(timeout: 10))
        app.firstLessonChoice.tap()
        XCTAssertTrue(app.buttons["다음 문제"].waitForExistence(timeout: 5))
        app.buttons["다음 문제"].tap()
        XCTAssertTrue(app.staticTexts["2/3"].waitForExistence(timeout: 5))
        app.firstLessonChoice.tap()
        XCTAssertTrue(app.buttons["다음 문제"].waitForExistence(timeout: 5))
        app.terminate()
        app.launchEnvironment = ["GT_TEST_STORE_ID": storeID, "GT_DEMO_TAB": "records"]
        app.launch()
        app.buttons["records-details"].tap()
        let record = recordedLearningRow("언제 콜할 만할까요?", in: app)
        XCTAssertTrue(record.label.contains("2문제"), record.label)
        print("NEXT_PERSISTED_RECORD: \(record.label)")
        attachLearning(app, name: "next-persists-exactly-two-answers")
    }

    /// `submit` names the answering button; nil taps the first answer choice.
    private func verifyCommittedAnswer(node: String, title: String, submit: String?) {
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR", "-glassTable.language", "korean"]
        let storeID = UUID().uuidString
        app.launchEnvironment = ["GT_TEST_STORE_ID": storeID, "GT_DEMO_NODE": node]
        app.launch()
        let control = submit.map { app.buttons[$0] } ?? app.firstLessonChoice
        XCTAssertTrue(control.waitForExistence(timeout: 15))
        control.tap()
        XCTAssertTrue(app.buttons["다음 문제"].waitForExistence(timeout: 15))
        app.terminate()
        app.launchEnvironment = ["GT_TEST_STORE_ID": storeID, "GT_DEMO_TAB": "records"]
        app.launch()
        let details = app.buttons["records-details"]
        revealLearning(details, in: app)
        details.tap()
        let recorded = recordedLearningRow(title, in: app)
        XCTAssertTrue(recorded.label.contains("1문제"), "The revealed answer must be saved before Next: \(recorded.label)")
        print("COMMITTED_PERSISTED_RECORD \(node): \(recorded.label)")
        attachLearning(app, name: "committed-before-next-\(node)")
    }

    private func recordedLearningRow(_ title: String, in app: XCUIApplication) -> XCUIElement {
        let row = app.descendants(matching: .any).matching(NSPredicate(
            format: "label BEGINSWITH %@", "\(title)."
        )).firstMatch
        revealLearning(row, in: app)
        print("RECORD_ROW: id=\(row.identifier), label=\(row.label), frame=\(row.frame)")
        return row
    }

    private func revealLearning(_ element: XCUIElement, in app: XCUIApplication) {
        XCTAssertTrue(element.waitForExistence(timeout: 10))
        for _ in 0..<30 {
            let window = app.windows.firstMatch.frame
            let scroll = app.scrollViews.firstMatch.frame
            let top = max(window.minY + 60, scroll.minY)
            let bottom = min(window.maxY - 20,
                             app.tabBars.firstMatch.exists ? app.tabBars.firstMatch.frame.minY : scroll.maxY)
            let frame = element.frame
            if frame.minY >= top - 0.5, frame.maxY <= bottom + 0.5, element.isHittable { return }
            let delta = max(-180, min(180, (top + bottom) / 2 - frame.midY))
            let start = app.coordinate(withNormalizedOffset: .zero)
                .withOffset(CGVector(dx: 25, dy: (top + bottom) / 2))
            start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 0, dy: delta)),
                        withVelocity: .slow, thenHoldForDuration: 0.2)
        }
        XCTFail("Could not reach \(element.label): \(element.frame)")
    }

    private func attachLearning(_ app: XCUIApplication, name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// The warm-up follows the welcome and the one-page pair rule.
    private func startWarmUp(in app: XCUIApplication) {
        app.buttons["firstLesson.start"].tap()
        XCTAssertTrue(app.staticTexts["firstLesson.teachPair.heading"].waitForExistence(timeout: 5))
        app.buttons["firstLesson.next"].tap()
        XCTAssertTrue(app.staticTexts["비교 1/5"].waitForExistence(timeout: 5))
    }

    private func firstLessonApp() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR", "-glassTable.language", "korean"]
        app.launchEnvironment = ["GT_TEST_STORE_ID": UUID().uuidString,
                                 "GT_TEST_FIRST_LESSON": "1"]
        return app
    }

    private func potCalculationDisclosure(in app: XCUIApplication) -> XCUIElement {
        // iOS 17 exposes the expanded-content control as a disclosure triangle.
        let disclosure = app.disclosureTriangles["계산 보기"]
        return disclosure.exists ? disclosure : app.buttons["계산 보기"]
    }

    private func firstButton(prefix: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", prefix)).firstMatch
    }
}
