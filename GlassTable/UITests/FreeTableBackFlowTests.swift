// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import XCTest

final class FreeTableBackFlowTests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    private func launch(_ language: String = "en", ax: Bool = false, phase: String = "raise-open",
                        players: Int = 4, back: String? = nil, contentSize: String? = nil,
                        measureGuide: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(\(language))", "-AppleLocale", language == "ko" ? "ko_KR" : "en_US"]
        if let size = contentSize ?? (ax ? "UICTContentSizeCategoryAccessibilityXXXL" : nil) {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", size]
        }
        app.launchEnvironment = ["GT_TEST_STORE_ID": UUID().uuidString, "GT_TEST_FIRST_LESSON": "0",
                                 "GT_DEMO_LANGUAGE": language, "GT_DEMO_TAB": "play", "GT_DEMO_PRACTICE": "1",
                                 "GT_DEMO_FREE_PHASE": phase, "GT_DEMO_PLAYERS": "\(players)"]
        if let back { app.launchEnvironment["GT_DEMO_FREE_BACK"] = back }
        if measureGuide { app.launchEnvironment["GT_TEST_FREE_GUIDE_TIMING"] = "1" }
        app.launch()
        let ready = back == "rules" || back == "hand"
            ? app.scrollViews["free-info-content"] : app.buttons["free-game-menu"]
        XCTAssertTrue(ready.waitForExistence(timeout: 15))
        return app
    }

    /// Opens a game-menu item: Quest, Hand history or Table guide.
    private func menu(_ app: XCUIApplication, _ id: String) {
        app.buttons["free-game-menu"].tap()
        let item = app.buttons[id]
        XCTAssertTrue(item.waitForExistence(timeout: 5), "Missing menu item \(id)")
        item.tap()
    }

    private func closeSheet(_ app: XCUIApplication) {
        let close = app.buttons["free-info-close"]
        close.tap()
        XCTAssertTrue(close.waitForNonExistence(timeout: 5))
    }

    private var hint: (XCUIApplication) -> XCUIElement { { $0.descendants(matching: .any)["free-hint"] } }

    func testChartSuggestionStaysHiddenUntilTheLearnerAsks() {
        let app = launch()
        app.buttons["free-raise-cancel"].tap()
        let show = app.buttons["free-hint-show"]
        XCTAssertTrue(show.waitForExistence(timeout: 5))
        XCTAssertFalse(hint(app).exists, "No suggestion before the learner asks for one")
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "value == %@", "Hint's pick")).firstMatch.exists)
        show.tap()
        XCTAssertTrue(hint(app).waitForExistence(timeout: 5))
        let verdict = app.descendants(matching: .any)["free-hint-verdict"]
        XCTAssertTrue(verdict.label.hasPrefix("Beginner chart's pick: "), verdict.label)
        XCTAssertTrue(app.descendants(matching: .any)["free-hint-bar"].exists, "A call has a break-even bar")
        let bar = app.descendants(matching: .any)["free-hint-bar"]
        let estimate = expectation(for: NSPredicate(format: "label CONTAINS %@", "Estimated pot share"),
                                   evaluatedWith: bar)
        wait(for: [estimate], timeout: 10)
        XCTAssertTrue(bar.label.contains("To break even you need 40% of the pot"), bar.label)
        XCTAssertTrue(bar.label.contains("Estimated from sampled deals with no more bets."), bar.label)
        XCTAssertFalse(show.exists)
        // The actions stay usable, and the suggested one is marked.
        for id in ["free-fold", "free-call", "free-raise"] { XCTAssertTrue(app.buttons[id].isHittable, id) }
        let picks = app.buttons.matching(NSPredicate(format: "value == %@", "Hint's pick"))
        XCTAssertEqual(picks.count, 1)
        attach(app, "hint-verdict")
    }

    func testWhyShowsThePriceRowsAndHideFoldsThemBack() {
        let app = launch()
        app.buttons["free-raise-cancel"].tap()
        app.buttons["free-hint-show"].tap()
        let why = app.buttons["free-hint-why"]
        XCTAssertTrue(why.waitForExistence(timeout: 5))
        XCTAssertEqual(why.label, "Why?")
        let fold = app.buttons["free-fold"]
        let foldFrame = fold.frame
        why.tap()
        for id in ["pot", "cost", "need"] {
            XCTAssertTrue(app.descendants(matching: .any)["free-hint-row-\(id)"].waitForExistence(timeout: 5), id)
        }
        XCTAssertTrue(app.descendants(matching: .any)["free-hint-row-need"].label.contains("40%"))
        let win = app.descendants(matching: .any)["free-hint-row-win"]
        XCTAssertTrue(win.waitForExistence(timeout: 10))
        XCTAssertTrue(win.label.contains("33%"), win.label)
        app.buttons["free-hint-details"].tap()
        XCTAssertTrue(app.staticTexts["free-hint-win-basis"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["free-hint-assumptions"].label.contains("with no more bets"))
        XCTAssertFalse(app.descendants(matching: .any)["free-hint-bar"].exists)
        XCTAssertEqual(why.label, "Hide")
        fold.waitForStableFrame()
        XCTAssertEqual(fold.frame.maxY, foldFrame.maxY, accuracy: 0.5, "The buttons stay put")
        attach(app, "hint-why")
        why.tap()
        XCTAssertTrue(app.descendants(matching: .any)["free-hint-bar"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.descendants(matching: .any)["free-hint-row-cost"].exists)
    }

    func testHintClosesFromTheCrossAndFromAnyAction() {
        let app = launch()
        app.buttons["free-raise-cancel"].tap()
        let dock = app.descendants(matching: .any)["free-dock"]
        let height = dock.frame.height
        let fold = app.buttons["free-fold"]
        let slots = fold.frame
        let show = app.buttons["free-hint-show"]
        show.tap()
        XCTAssertTrue(hint(app).waitForExistence(timeout: 5))
        dock.waitForStableFrame()
        XCTAssertGreaterThan(dock.frame.height, height + 0.5, "The dock grows for the hint (D65)")
        XCTAssertEqual(fold.frame.minY, slots.minY, accuracy: 0.5, "and grows upward, so the buttons stay put")
        app.buttons["free-hint-close"].tap()
        XCTAssertTrue(show.waitForExistence(timeout: 5))
        XCTAssertFalse(hint(app).exists)
        show.tap()
        XCTAssertTrue(hint(app).waitForExistence(timeout: 5))
        app.buttons["free-raise"].tap()
        XCTAssertTrue(app.buttons["free-raise-confirm"].waitForExistence(timeout: 5))
        XCTAssertFalse(hint(app).exists)
        app.buttons["free-raise-cancel"].tap()
        XCTAssertTrue(show.waitForExistence(timeout: 5))
        XCTAssertFalse(hint(app).exists, "Raise closed the hint for good")
    }

    func testHintLeavesTheTableScrollableAtLargestStandardSize() {
        let app = launch(contentSize: "UICTContentSizeCategoryXXXL")
        app.buttons["free-raise-cancel"].tap()
        app.buttons["free-hint-show"].tap()
        let table = app.scrollViews["free-table-scroll"]
        XCTAssertTrue(table.waitForExistence(timeout: 5))
        reveal(app.otherElements["practice-0"], app: app, scroll: table)
        app.buttons["free-hint-why"].tap()
        reveal(app.otherElements["practice-0"], app: app, scroll: table)
        attach(app, "standard-XXXL-table-remains-reachable")
        XCTAssertTrue(app.buttons["free-call"].isHittable)
    }

    /// An iPhone SE shows only part of the table above Raise or an open hint. The part it opens
    /// on holds the learner's own cards, which both choices are about.
    func testRaiseAndHintKeepTheLearnersCardsInView() {
        let app = launch()
        let seat = app.descendants(matching: .any)["practice-0"]
        let dock = app.descendants(matching: .any)["free-dock"]
        XCTAssertTrue(app.buttons["free-raise-confirm"].waitForExistence(timeout: 5))
        XCTAssertLessThanOrEqual(seat.frame.maxY, dock.frame.minY + 1, "Raise hides the learner's cards")
        attach(app, "own-cards-above-raise")
        app.buttons["free-raise-cancel"].tap()
        let show = app.buttons["free-hint-show"]
        XCTAssertTrue(show.waitForExistence(timeout: 5))
        XCTAssertLessThanOrEqual(seat.frame.maxY, dock.frame.minY + 1, "The panel hides the learner's cards")
        show.tap()
        let estimate = expectation(for: NSPredicate(format: "label CONTAINS %@", "Estimated pot share"),
                                   evaluatedWith: app.descendants(matching: .any)["free-hint-bar"])
        wait(for: [estimate], timeout: 10)
        XCTAssertLessThanOrEqual(seat.frame.maxY, dock.frame.minY + 1, "The hint hides the learner's cards")
        attach(app, "own-cards-above-hint")
    }

    func testMenuOpensHistoryAndGuide() {
        let app = launch()
        app.buttons["free-raise-cancel"].tap()
        XCTAssertFalse(app.buttons["free-table-help"].exists)
        XCTAssertFalse(app.buttons["free-quest"].exists, "The quest moved to the game menu")
        menu(app, "free-menu-history")
        XCTAssertTrue(app.descendants(matching: .any)["free-table-history"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.descendants(matching: .any)["free-decision-review"].exists)
        attach(app, "menu-history")
        closeSheet(app)
        menu(app, "free-menu-guide")
        XCTAssertTrue(app.staticTexts["Your cards"].waitForExistence(timeout: 5))
        attach(app, "menu-guide")
        closeSheet(app)
        XCTAssertTrue(app.buttons["free-fold"].waitForExistence(timeout: 5))
        menu(app, "free-menu-quest")
        XCTAssertTrue(app.descendants(matching: .any)["free-quest-content"].waitForExistence(timeout: 5))
    }

    func testFlopMathShowsMadeHandWithoutCrash() {
        let app = launch(phase: "raise-postflop")
        app.buttons["free-raise-cancel"].tap()
        app.buttons["free-hint-show"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["free-hint-line"].waitForExistence(timeout: 5))
        app.buttons["free-hint-why"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["free-hint-row-cost"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.descendants(matching: .any)["free-hint-row-need"].exists, "Checking is free")
        XCTAssertFalse(app.descendants(matching: .any)["free-hint-row-win"].exists)
        attach(app, "flop-hint")
    }

    func testRepeatedHelpReversalKeepsTheUncommittedDecision() {
        let app = launch(phase: "raise-postflop")
        app.buttons["free-raise-cancel"].tap()
        let fold = app.buttons["free-fold"]
        let original = fold.label
        let check = app.buttons["free-check"]
        XCTAssertTrue(check.exists)
        XCTAssertTrue(check.isEnabled)
        let checkBefore = check.label
        let hero = app.otherElements["practice-0"]
        let pot = app.descendants(matching: .any)["table-pot"]
        XCTAssertTrue(hero.exists)
        XCTAssertTrue(pot.exists)
        let heroBefore = hero.label
        let potBefore = pot.label
        XCTAssertFalse(heroBefore.isEmpty)
        XCTAssertFalse(potBefore.isEmpty)
        for _ in 0..<5 {
            app.buttons["free-hint-show"].tap()
            app.buttons["free-hint-why"].tap()
            app.buttons["free-hint-close"].tap()
        }
        XCTAssertTrue(check.isEnabled)
        XCTAssertEqual(check.label, checkBefore)
        XCTAssertFalse(fold.isEnabled, "With nothing owed, the hint must not enable a fold")
        XCTAssertEqual(fold.label, original)
        XCTAssertEqual(hero.label, heroBefore)
        XCTAssertEqual(pot.label, potBefore)
        XCTAssertFalse(app.buttons["free-next-hand"].exists)
        attach(app, "help-reversal-uncommitted-decision")
    }

    func testAXKOMathRulesReachable() { axReach("ko") }
    func testAXENMathRulesReachable() { axReach("en") }

    func testReviewThisHandWalksThroughEveryDecisionThenTheShowdown() {
        let app = launch(phase: "result-review")
        app.buttons["free-review"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["free-review-highlight"].waitForExistence(timeout: 5))
        revealHandReviewDetails(in: app).tap()
        let progress = app.staticTexts["coach-progress"]
        XCTAssertTrue(progress.waitForExistence(timeout: 5))
        XCTAssertTrue(progress.label.hasPrefix("Step 1 of "), progress.label)
        let pages = Int(progress.label.replacingOccurrences(of: "Step 1 of ", with: "")) ?? 0
        XCTAssertGreaterThanOrEqual(pages, 2, "At least one decision and the ending")
        XCTAssertFalse(app.buttons["coach-back"].exists)
        for page in 1..<pages {
            XCTAssertEqual(progress.label, "Step \(page) of \(pages)")
            XCTAssertTrue(app.descendants(matching: .any)["coach-table"].firstMatch.exists)
            XCTAssertTrue(app.descendants(matching: .any)["coach-decision-details"].firstMatch.exists)
            let verdict = app.staticTexts["coach-verdict"]
            for _ in 0..<6 where !verdict.exists { app.swipeUp() }
            XCTAssertTrue(verdict.exists)
            XCTAssertTrue(["The same choice as the chart.", "The chart accepts this choice, too.",
                           "The chart suggests another choice."].contains(verdict.label), verdict.label)
            attach(app, "hand-coach-step-\(page)")
            app.buttons["coach-next"].tap()
        }
        XCTAssertTrue(app.staticTexts["How it ended"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["coach-verdict"].exists)
        attach(app, "hand-coach-ending")
        app.buttons["coach-back"].tap()
        XCTAssertEqual(progress.label, "Step \(pages - 1) of \(pages)")
        app.buttons["coach-next"].tap()
        app.buttons["coach-done"].tap()
        XCTAssertTrue(app.buttons["free-next-hand"].waitForExistence(timeout: 5))
    }

    /// Back and Next sit on the shared step row: a narrow Previous beside Next, stacked
    /// at the accessibility sizes, where the old row never stacked.
    func testHandCoachUsesTheStepRow() { coachStepRow(ax: false) }
    func testHandCoachUsesTheStepRowAX5() { coachStepRow(ax: true) }

    private func coachStepRow(ax: Bool) {
        let app = launch(ax: ax, phase: "result-review")
        let review = app.buttons["free-review"]
        for _ in 0..<6 where !review.isHittable { app.swipeUp() }
        review.tap()
        let detail = revealHandReviewDetails(in: app)
        attach(app, "review-decisions-before-launch")
        detail.tap()
        let next = app.buttons["coach-next"]
        XCTAssertTrue(next.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["coach-back"].exists, "No Previous on the first step")
        next.tap()
        let back = app.buttons["coach-back"]
        XCTAssertTrue(back.waitForExistence(timeout: 5))
        let forward = app.buttons.matching(NSPredicate(format: "identifier IN %@", ["coach-next", "coach-done"])).firstMatch
        XCTAssertTrue(back.isHittable)
        XCTAssertTrue(forward.isHittable)
        if ax {
            XCTAssertLessThanOrEqual(back.frame.maxY, forward.frame.minY + 1, "Stacked, Previous on top")
        } else {
            XCTAssertEqual(back.frame.midY, forward.frame.midY, accuracy: 2)
            XCTAssertLessThan(back.frame.width, forward.frame.width * 0.7)
        }
        attach(app, "steprow-coach-\(ax ? "AX5" : "L")")
        back.tap()
        XCTAssertFalse(app.buttons["coach-back"].waitForExistence(timeout: 2))
    }

    /// "Chen score" in Computer choices opens the glossary, which defines it.
    func testComputerChoicesLinkTheChenScoreToTheGlossary() {
        let app = launch()
        app.buttons["free-raise-cancel"].tap()
        menu(app, "free-menu-guide")
        let body = app.scrollViews["free-info-content"]
        let policy = app.buttons["free-table-policy-toggle"]
        reveal(policy, app: app, scroll: body)
        let chip = app.buttons["free-policy-chen-glossary"]
        expand(policy, showing: chip)
        // The chip sits far down the long guide. A slow drag near the open toggle can
        // read as a tap that folds it again, so flick the sheet instead.
        for _ in 0..<20 where !chip.isHittable { body.swipeUp(velocity: .slow) }
        for _ in 0..<4 where !chip.isHittable { body.swipeDown(velocity: .slow) }
        XCTAssertTrue(chip.isHittable)
        attach(app, "policy-chen-chip")
        chip.tap()
        let entry = app.staticTexts["Hand score (Chen)"]
        for _ in 0..<12 where !entry.isHittable { app.swipeUp() }
        XCTAssertTrue(entry.isHittable)
        attach(app, "glossary-chen")
    }

    func testSettledReviewChanceAndResponsiveTabs() {
        let app = launch(phase: "result-review")
        menu(app, "free-menu-history")
        let review = app.descendants(matching: .any)["free-decision-review"]
        XCTAssertTrue(review.waitForExistence(timeout: 5))
        let rows = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@", "free-decision-demo-review-two-"))
        guard let first = rows.allElementsBoundByIndex.first, let last = rows.allElementsBoundByIndex.last else {
            XCTFail("No decision rows in settled review: \(app.debugDescription)"); return
        }
        reveal(last, app: app, scroll: app.scrollViews["free-info-content"], windowBottomInset: 28)
        let ready = expectation(for: NSPredicate(format: "label CONTAINS %@ AND NOT label CONTAINS %@", "Your share vs. shown cards", "…"), evaluatedWith: last)
        wait(for: [ready], timeout: 20)
        print("review scroll viewport=\(app.scrollViews["free-info-content"].frame), dock=\(app.descendants(matching: .any)["free-dock"].frame)")
        reveal(first, app: app, scroll: app.scrollViews["free-info-content"], windowBottomInset: 28)
        attach(app, "river-review-first-row")
        reveal(last, app: app, scroll: app.scrollViews["free-info-content"], windowBottomInset: 28)
        attach(app, "river-review-last-row")
        closeSheet(app)
        menu(app, "free-menu-guide")
        XCTAssertTrue(app.staticTexts["Your cards"].waitForExistence(timeout: 5))
        closeSheet(app)
        menu(app, "free-menu-history")
        XCTAssertTrue(review.waitForExistence(timeout: 5))
    }

    func testPreflopEquityWorkKeepsTabsResponsiveOnLeaveAndReopen() throws {
        let app = launch(phase: "result-all-in", players: 2, measureGuide: true)
        menu(app, "free-menu-history")
        XCTAssertTrue(app.descendants(matching: .any)["free-decision-review"].waitForExistence(timeout: 5))
        for _ in 0..<2 {
            closeSheet(app)
            app.buttons["free-game-menu"].tap()
            let guide = app.buttons["free-menu-guide"]
            XCTAssertTrue(guide.waitForExistence(timeout: 5))
            guide.tap()
            let visible = expectation(for: NSPredicate(format: "hittable == true"),
                                      evaluatedWith: app.staticTexts["Your cards"])
            wait(for: [visible], timeout: 5)
            let presentedAt = ProcessInfo.processInfo.systemUptime
            let prefix = "free-guide-timing-"
            let timing = app.staticTexts.matching(NSPredicate(format: "identifier BEGINSWITH %@", prefix)).firstMatch
            XCTAssertTrue(timing.exists, "Missing guide action timestamp")
            let requestedAt = try XCTUnwrap(Double(timing.identifier.dropFirst(prefix.count)))
            let latency = presentedAt - requestedAt
            XCTAssertGreaterThanOrEqual(latency, 0)
            XCTAssertLessThan(latency, 5, "Guide presentation should stay responsive during equity work")
            closeSheet(app)
            menu(app, "free-menu-history")
            XCTAssertTrue(app.descendants(matching: .any)["free-decision-review"].waitForExistence(timeout: 5))
        }
        attach(app, "preflop-background-responsive")
    }

    func testManualCardRevealDoesNotAddReviewEquity() {
        let app = launch(phase: "result-fold", players: 2)
        menu(app, "free-menu-history")
        let rows = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@", "free-decision-demo-fold-review-"))
        let row = rows.firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        let before = row.label
        XCTAssertTrue(before.contains("Opponent cards unknown"), before)
        let toggle = app.switches["free-review-folded"]
        reveal(toggle, app: app, scroll: app.scrollViews["free-info-content"])
        toggle.tap()
        XCTAssertEqual(row.label, before)
        attach(app, "manual-reveal-chance-unchanged")
    }

    func testAXKOExpandedPolicyEndReachable() { policyEndReach("ko") }
    func testAXENExpandedPolicyEndReachable() { policyEndReach("en") }

    private func policyEndReach(_ language: String) {
        let app = launch(language, ax: true, players: 4)
        menu(app, "free-menu-guide")
        let body = app.scrollViews["free-info-content"]
        let policy = app.buttons["free-table-policy-toggle"]
        reveal(policy, app: app, scroll: body)
        let text = language == "ko"
            ? "컴퓨터는 각 베팅 라운드에 벳하거나 올리는 행동을 한 번만 해요. 그 뒤에는 콜하거나 체크해요. 내가 벳하거나 올리는 횟수에는 제한이 없어요."
            : "Each computer bets or raises at most once per betting round. After that, it calls or checks. This does not limit your own raises."
        let end = app.staticTexts.matching(NSPredicate(format: "label == %@", text)).firstMatch
        expand(policy, showing: end)
        // On a loaded runner the expanded policy can take longer than 5s to appear.
        XCTAssertTrue(end.waitForExistence(timeout: 15))
        for bottomEdge in [false, true] {
            var unchanged = 0
            for _ in 0..<150 {
                end.waitForStableFrame()
                let frame = end.frame, viewport = body.frame, window = app.windows.firstMatch.frame
                let top = max(130, viewport.minY), bottom = min(window.maxY - 20, viewport.maxY)
                let height = min(60, frame.height)
                let edgeTop = bottomEdge ? frame.maxY - height : frame.minY
                let edgeBottom = edgeTop + height
                let aligned = edgeTop >= top - 0.5 && edgeBottom <= bottom + 0.5
                if aligned { break }
                let difference = bottomEdge ? edgeBottom - bottom : edgeTop - top
                let downward = difference < 0
                let distance = abs(difference)
                // A small correction can stay inside the runner's pan activation distance.
                let amount = max(60, min(bottom - top - 60, distance + 2))
                var startY = downward ? top + 30 : min(bottom - 30, window.maxY - 80)
                // A drag that starts on the policy toggle moves nothing (CI run 39113342589).
                let toggle = policy.frame
                if startY >= toggle.minY - 10 && startY <= toggle.maxY + 10 {
                    startY = downward ? min(toggle.maxY + 20, bottom - 10) : max(toggle.minY - 20, top + 10)
                }
                let start = app.coordinate(withNormalizedOffset: .zero)
                    .withOffset(CGVector(dx: viewport.maxX - 12, dy: startY))
                let delta = downward ? amount : -amount
                start.slowDrag(by: CGVector(dx: 0, dy: delta))
                end.waitForStableFrame()
                unchanged = abs(end.frame.minY - frame.minY) < 0.5 ? unchanged + 1 : 0
                XCTAssertLessThan(unchanged, 5, "No policy scroll progress: \(end.frame), viewport \(body.frame)")
            }
            end.waitForStableFrame()
            let frame = end.frame, viewport = body.frame, window = app.windows.firstMatch.frame
            let edgeTop = bottomEdge ? frame.maxY - min(60, frame.height) : frame.minY
            XCTAssertGreaterThanOrEqual(edgeTop, max(130, viewport.minY) - 0.5)
            XCTAssertLessThanOrEqual(edgeTop + min(60, frame.height), min(window.maxY - 20, viewport.maxY) + 0.5)
            print("\(language) expanded policy paragraph=\(frame), body=\(viewport), end=\(bottomEdge)")
            attach(app, "\(language)-AX-expanded-policy-\(bottomEdge ? "last" : "first")-portion")
        }
    }

    private func axReach(_ language: String) {
        let app = launch(language, ax: true)
        let dock = app.descendants(matching: .any)["free-dock"]
        let bottom = dock.frame.maxY
        let outer = app.scrollViews["free-dock-content"]
        let cancel = app.buttons["free-raise-cancel"]
        reveal(cancel, app: app, scroll: outer)
        cancel.tap()
        XCTAssertEqual(dock.frame.maxY, bottom, accuracy: 0.5)
        let show = app.buttons["free-hint-show"]
        let turn = app.scrollViews["free-turn-content"]
        let usesPinnedHeader = turn.exists
        // From AX3 up the Hint button sits under the actions as a full-width row (F20),
        // not in the turn header.
        if outer.exists {
            reveal(show, app: app, scroll: outer)
        } else {
            XCTAssertTrue(show.waitForExistence(timeout: 5))
            XCTAssertTrue(show.isHittable, "The full-width Hint row is on screen without scrolling")
        }
        let bettingActions = ["free-fold", "free-call", "free-raise"].map { app.buttons[$0] }
        let closedFrames = bettingActions.map {
            $0.waitForStableFrame()
            return $0.frame
        }
        show.tap()
        let why = app.buttons["free-hint-why"]
        let hintBody = app.scrollViews["free-hint-content"]
        if usesPinnedHeader {
            XCTAssertTrue(hintBody.waitForExistence(timeout: 5))
            let card = app.descendants(matching: .any)["free-hint"]
            XCTAssertTrue(card.waitForExistence(timeout: 5))
            card.waitForStableFrame()
            XCTAssertEqual(card.frame.minY, hintBody.frame.minY, accuracy: 1,
                           "The Hint starts at the top after opening from a scrolled turn header")
        }
        reveal(why, app: app, scroll: hintBody.exists ? hintBody : outer)
        XCTAssertTrue(why.isHittable)
        why.tap()
        let explanation = app.scrollViews["free-hint-explanation"]
        XCTAssertTrue(explanation.waitForExistence(timeout: 5))
        let back = app.buttons["free-hint-back-to-decision"]
        XCTAssertTrue(back.isHittable)
        let need = app.descendants(matching: .any)["free-hint-row-need"]
        reveal(need, app: app, scroll: explanation, windowBottomInset: back.frame.height + 35)
        XCTAssertTrue(need.label.contains("40%"), need.label)
        attach(app, "\(language)-AX-hint-why")
        let details = explanation.buttons["free-hint-details"]
        XCTAssertTrue(details.waitForExistence(timeout: 15))
        // The bar reaches 18 points above its button. Under it, the drag would start on the bar.
        reveal(details, app: app, scroll: explanation,
               windowBottomInset: app.windows.firstMatch.frame.maxY - back.frame.minY + 18)
        let value = details.value as? String, top = details.frame.minY
        details.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).slowDrag(by: CGVector(dx: 0, dy: 80))
        details.waitForStableFrame()
        XCTAssertGreaterThan(details.frame.minY, top + 40, "The explanation scrolls")
        XCTAssertEqual(details.value as? String, value, "A scroll that starts on Details does not open it")
        let rule = app.descendants(matching: .any)["free-hint-rule"]
        reveal(rule, app: app, scroll: explanation, windowBottomInset: back.frame.height + 35)
        back.tap()
        XCTAssertTrue(explanation.waitForNonExistence(timeout: 5))
        attach(app, "\(language)-AX-hint")
        for (action, closedFrame) in zip(bettingActions, closedFrames) {
            XCTAssertTrue(action.isHittable, "\(action.identifier) stays visible while Hint scrolls")
            XCTAssertEqual(action.frame.minY, closedFrame.minY, accuracy: 1,
                           "\(action.identifier) stays in the same place")
        }
        let close = app.buttons["free-hint-close"]
        reveal(close, app: app, scroll: hintBody.exists ? hintBody : outer)
        close.tap()
        XCTAssertTrue(show.waitForExistence(timeout: 5))
        XCTAssertEqual(dock.frame.maxY, bottom, accuracy: 0.5)
        menu(app, "free-menu-guide")
        let body = app.scrollViews["free-info-content"]
        let policy = app.buttons["free-table-policy-toggle"]
        reveal(policy, app: app, scroll: body)
        attach(app, "\(language)-AX-rules-policy")
        XCTAssertTrue(policy.isHittable)
        closeSheet(app)
        let raise = app.buttons["free-raise"]
        XCTAssertTrue(raise.isHittable, "Raise stays in reach when Hint closes")
        raise.tap()
        XCTAssertTrue(app.buttons["free-raise-confirm"].waitForExistence(timeout: 5))
        XCTAssertEqual(dock.frame.maxY, bottom, accuracy: 0.5)
        let commit = app.buttons["free-raise-confirm"]
        reveal(commit, app: app, scroll: outer)
        attach(app, "\(language)-AX-stable-shell-raise-commit")
    }

    func testAXKOCreamSeatGuideReadable() { creamGuideReach("ko") }
    func testAXENCreamSeatGuideReadable() { creamGuideReach("en") }

    private func creamGuideReach(_ language: String) {
        let app = launch(language, ax: true, back: "rules")
        let body = app.scrollViews["free-info-content"]
        let text = language == "ko"
            ? "크림색 자리가 나예요. 내 카드는 나만 볼 수 있어요."
            : "The cream seat is yours. Only you can see your cards."
        let detail = app.staticTexts.matching(NSPredicate(format: "label == %@", text)).firstMatch
        XCTAssertTrue(detail.waitForExistence(timeout: 5))
        let window = app.windows.firstMatch.frame
        let top = max(130, body.frame.minY), bottom = min(window.maxY - 20, body.frame.maxY)
        XCTAssertGreaterThanOrEqual(detail.frame.minY, top - 0.5)
        print("\(language) cream guide first detail=\(detail.frame), body=\(body.frame)")
        attach(app, "\(language)-AX-cream-guide-first-portion")
        for index in 0..<20 where detail.frame.maxY > bottom + 0.5 {
            let delta = max(-60, min(-24, bottom - detail.frame.maxY - 2))
            let start = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: window.midX, dy: bottom - 60))
            start.press(forDuration: 0.5, thenDragTo: start.withOffset(CGVector(dx: 0, dy: delta)),
                        withVelocity: .slow, thenHoldForDuration: 0.5)
            print("\(language) cream guide portion\(index) detail=\(detail.frame)")
            attach(app, "\(language)-AX-cream-guide-middle-\(index)")
        }
        XCTAssertLessThanOrEqual(detail.frame.maxY, bottom + 0.5)
        XCTAssertGreaterThan(detail.frame.maxY, top + 40)
        print("\(language) cream guide detail=\(detail.frame), body=\(body.frame)")
        attach(app, "\(language)-AX-cream-guide-last-portion")
    }

    /// Opens a disclosure only if its content is not already there. The last short reveal
    /// drag can start beside the toggle and open it on release (a GitHub runner's recording
    /// showed it open before the tap), and a second tap would close it again.
    private func expand(_ toggle: XCUIElement, showing content: XCUIElement) {
        toggle.waitForStableFrame()
        if !content.waitForExistence(timeout: 1) { toggle.tap() }
    }

    private func reveal(_ target: XCUIElement, app: XCUIApplication, scroll: XCUIElement,
                        windowBottomInset: CGFloat = 20) {
        XCTAssertTrue(target.waitForExistence(timeout: 5))
        let window = app.windows.firstMatch.frame
        for _ in 0..<60 {
            target.waitForStableFrame()
            let frame = target.frame
            let top = max(130, scroll.frame.minY)
            let bottom = min(window.maxY - windowBottomInset, scroll.frame.maxY)
            if frame.minY >= top - 0.5 && frame.maxY <= bottom + 0.5 { return }
            let distant = frame.minY > bottom + 300
            print("reveal \(target.identifier): target=\(frame), viewport=\(top)...\(bottom)")
            var startY = min(bottom - 50, window.maxY - 80)
            // A short slow drag that starts on a button can register as a tap on it.
            if startY >= frame.minY && startY <= frame.maxY {
                startY = frame.minY - 10 > top + 10 ? frame.minY - 10 : min(frame.maxY + 10, bottom - 10)
            }
            let x = max(25, scroll.frame.minX + 5)
            let start = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: x, dy: startY))
            let delta: CGFloat
            if distant {
                delta = -min(320, max(90, bottom - top - 85))
            } else {
                delta = frame.maxY > bottom
                    ? max(-120, min(-24, bottom - frame.maxY - 2))
                    : min(120, max(24, top - frame.minY + 2))
            }
            start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 0, dy: delta)),
                        withVelocity: distant ? .fast : .slow, thenHoldForDuration: 0.3)
        }
        attach(app, "unreachable-\(target.identifier)")
        XCTFail("Unreachable target \(target.identifier): \(target.frame), scroll \(scroll.frame)")
    }

    private func attach(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name; attachment.lifetime = .keepAlways; add(attachment)
    }
}
