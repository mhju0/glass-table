// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import XCTest

final class UnitAFlowTests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    func testPrivateCardsResumeAndRetrySameDeal() {
        let app = launch(start: "1")
        XCTAssertTrue(activity("A1-example", app).exists)
        attach(app, "unit-a-private-cards-en-light")
        tap("next", app)

        // A1-01 is answered by tapping the learner's own two cards.
        let first = activity("A1-01", app)
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        XCTAssertTrue(ownershipCard("Qh", app).exists)
        XCTAssertFalse(button("submit", app).isEnabled)
        pick(["Qh"], app)
        XCTAssertFalse(button("submit", app).isEnabled, "Check waits for both cards")
        reopen(app)
        XCTAssertTrue(ownershipCard("Qh", app).isSelected, "Relaunch restores the unconfirmed card")
        pick(["2s"], app)
        XCTAssertTrue(button("submit", app).isEnabled)
        tap("submit", app)
        XCTAssertEqual(element("feedback", app).label, "Not quite")

        // The first check is the saved answer, so a relaunch shows the miss again.
        reopen(app)
        XCTAssertTrue(first.exists)
        XCTAssertEqual(element("feedback", app).label, "Not quite")
        XCTAssertFalse(button("submit", app).exists)
        XCTAssertTrue(ownershipCard("Qh", app).isSelected)
        XCTAssertTrue(ownershipCard("2s", app).isSelected)
        tap("try-again", app)
        XCTAssertTrue(ownershipCard("Qh", app).isSelected, "Keep the original right card")
        pick(["4c"], app)
        tap("submit", app)
        XCTAssertEqual(element("feedback", app).label, "That's right")
        reopen(app)
        XCTAssertEqual(element("feedback", app).label, "That's right")
        XCTAssertTrue(button("next", app).isEnabled)
        tap("next", app)
        for correct in [1, 1] { answer(correct, in: app) }
        pick(["4s", "7h", "9d", "Kh"], app)
        tap("submit", app)
        tap("next", app)

        let phase = element("phase", app)
        let retry = NSPredicate(format: "label == %@", "Retry missed questions")
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: retry, object: phase)],
                                      timeout: 6), .completed,
                       "Next should open the missed question; phase is \(phase.label)")
        XCTAssertTrue(first.exists)
        XCTAssertTrue(ownershipCard("4c", app).exists)
        XCTAssertFalse(element("feedback", app).exists)
        XCTAssertFalse(button("submit", app).isEnabled)
        attach(app, "unit-a-exact-retry-en-light")
        pick(["Qh", "4c"], app)
        tap("submit", app)
        tap("next", app)
        XCTAssertEqual(element("first-score", app).label, "3 of 4 correct")
        XCTAssertEqual(element("retry-score", app).label, "1 of 1 correct")
        tap("next", app)
        XCTAssertTrue(activity("A2-example", app).exists)
        for suit in ["Hearts", "Diamonds", "Clubs", "Spades"] {
            XCTAssertTrue(app.staticTexts[suit].exists)
        }
        attach(app, "unit-a-rank-and-suit-en-light")

        button("close", app).tap()
        assertRankAndSuitDeck(app)
        app.tabBars.buttons.element(boundBy: 1).tap()
        app.tabBars.buttons.element(boundBy: 0).tap()
        assertRankAndSuitDeck(app)
        app.terminate()
        app.launch()
        assertRankAndSuitDeck(app)
    }

    private func assertRankAndSuitDeck(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let selected = NSPredicate(format: "value BEGINSWITH %@", "Lesson 2 of 5, Rank and suit")
        let deck = app.learnDeck
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: selected, object: deck)],
                                       timeout: 8), .completed, deck.deckValue, file: file, line: line)
    }

    func testStageControlsRevealSharedCardsInOrder() {
        let app = launch(start: "streets")
        XCTAssertTrue(activity("A4-preflop", app).exists)
        let board = element("cards-shared", app)
        XCTAssertEqual(board.value as? String, "No cards yet")
        let privateCards = element("cards-mine", app).value as? String
        XCTAssertNotNil(privateCards)
        attach(app, "unit-a-preflop-en-light")

        var previous: [String] = []
        for (stage, count) in [("flop", 3), ("turn", 4), ("river", 5)] {
            tap("next", app)
            XCTAssertTrue(activity("A4-\(stage)", app).exists)
            XCTAssertEqual(element("cards-mine", app).value as? String, privateCards)
            let visible = spokenCards(board)
            XCTAssertEqual(visible.count, count)
            XCTAssertEqual(Array(visible.prefix(previous.count)), previous)
            previous = visible
            if stage == "flop" || stage == "river" { attach(app, "unit-a-\(stage)-en-light") }
        }
        tap("next", app)
        XCTAssertTrue(activity("A4-01", app).exists)
    }

    func testFoldEndingHidesCardsAndShowdownRevealsAtAX5() {
        let fold = launch(start: "endings")
        tap("next", fold)
        XCTAssertTrue(activity("A5-branch", fold).exists)
        XCTAssertFalse(element("cards-opponent", fold).exists)
        tap("choice-0", fold)
        tap("submit", fold)
        XCTAssertEqual(element("feedback", fold).label, "This hand has ended")
        XCTAssertFalse(element("cards-opponent", fold).exists)
        XCTAssertEqual(spokenCards(element("cards-shared", fold)).count, 3)
        attach(fold, "unit-a-fold-en-light")
        tap("next", fold)
        XCTAssertTrue(activity("A5-01", fold).exists)
        pick(["7h", "Jd"], fold)
        tap("submit", fold)
        tap("next", fold)
        for index in [0, 1, 0] { answer(index, in: fold) }
        XCTAssertEqual(element("title", fold).label, "Review results")
        XCTAssertEqual(element("first-score", fold).label, "4 of 4 correct")
        tap("next", fold)
        XCTAssertEqual(element("title", fold).label, "Unit complete")
        XCTAssertEqual(element("first-score", fold).label, "4 of 4 correct")
        XCTAssertTrue(element("earlier-a1", fold).label.contains("First answers 2/4"))
        XCTAssertTrue(element("earlier-a4", fold).exists)
        attach(fold, "unit-a-complete-en-light")
        fold.terminate()

        let showdown = launch(start: "endings", english: false, largeText: true)
        tap("next", showdown)
        XCTAssertTrue(activity("A5-branch", showdown).exists)
        XCTAssertFalse(element("cards-opponent", showdown).exists)
        tap("choice-1", showdown)
        tap("submit", showdown)
        XCTAssertEqual(element("feedback", showdown).label, "핸드 종료")
        XCTAssertEqual(spokenCards(element("cards-opponent", showdown)).count, 2)
        XCTAssertEqual(spokenCards(element("cards-shared", showdown)).count, 5)
        XCTAssertTrue(button("next", showdown).isHittable)
        reveal(element("explanation", showdown), in: showdown)
        attach(showdown, "unit-a-showdown-ko-dark-ax5")
        tap("next", showdown)
        XCTAssertTrue(activity("A5-01", showdown).exists)
        XCTAssertFalse(element("feedback", showdown).exists)
        pick(["7h"], showdown)
        XCTAssertFalse(button("submit", showdown).isEnabled)
        pick(["Jd"], showdown)
        XCTAssertTrue(button("submit", showdown).isHittable)
        XCTAssertTrue(button("submit", showdown).isEnabled)
        attach(showdown, "unit-a-checkpoint-ko-dark-ax5")
    }

    private func launch(start: String, english: Bool = true, largeText: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment = ["GT_TEST_STORE_ID": UUID().uuidString, "GT_TEST_FIRST_LESSON": "0",
                                 "GT_DEMO_UNIT_A": start, "GT_DEMO_LANGUAGE": english ? "en" : "ko"]
        app.launchArguments = ["-appAppearance", english ? "light" : "dark",
                               "-UIPreferredContentSizeCategoryName",
                               largeText ? "UICTContentSizeCategoryAccessibilityXXXL" : "UICTContentSizeCategoryL"]
        app.launch()
        XCTAssertTrue(button("close", app).waitForExistence(timeout: 15))
        return app
    }

    private func reopen(_ app: XCUIApplication) {
        app.terminate()
        app.launchEnvironment.removeValue(forKey: "GT_DEMO_UNIT_A")
        app.launch()
        app.openDeckLesson()
        XCTAssertTrue(button("close", app).waitForExistence(timeout: 10))
    }

    private func answer(_ index: Int, in app: XCUIApplication) {
        tap("choice-\(index)", app)
        tap("submit", app)
        tap("next", app)
    }

    private func ownershipCard(_ card: String, _ app: XCUIApplication) -> XCUIElement {
        app.buttons["ownership-card-\(card)"]
    }

    private func pick(_ cards: [String], _ app: XCUIApplication) {
        for card in cards {
            let target = ownershipCard(card, app)
            XCTAssertTrue(target.waitForExistence(timeout: 6), card)
            reveal(target, in: app, entireTarget: true)
            XCTAssertTrue(target.isEnabled, card)
            target.press(forDuration: 0.12)
            let selected = NSPredicate(format: "selected == true")
            XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: selected, object: target)],
                                          timeout: 5), .completed, "\(card) should register as selected")
        }
    }

    private func tap(_ name: String, _ app: XCUIApplication) {
        let target = button(name, app)
        XCTAssertTrue(target.waitForExistence(timeout: 6), name)
        if name.hasPrefix("choice-") { reveal(target, in: app, entireTarget: true) }
        XCTAssertTrue(target.isHittable, name)
        XCTAssertTrue(target.isEnabled, name)
        target.press(forDuration: 0.12)
    }

    private func reveal(_ target: XCUIElement, in app: XCUIApplication, entireTarget: Bool = false) {
        let scroll = app.scrollViews["unit-a-scroll"]
        let submit = button("submit", app)
        let dock = submit.exists ? submit : button("next", app)
        let top = button("close", app).frame.maxY
        let bottom = dock.frame.minY
        func reachable() -> Bool {
            let frame = target.frame
            let visible = entireTarget ? frame.minY >= top && frame.maxY <= bottom
                : frame.midY > top && frame.midY < bottom
            return visible && target.isHittable
        }
        for _ in 0..<8 {
            target.waitForStableFrame()
            if reachable() { return }
            let frame = target.frame
            let upperEdge = entireTarget ? frame.minY : frame.midY
            if upperEdge < top { scroll.swipeDown() } else { scroll.swipeUp() }
        }
        XCTAssertTrue(reachable(), target.debugDescription)
    }

    private func spokenCards(_ group: XCUIElement) -> [String] {
        (group.value as? String)?.components(separatedBy: ", ")
            .filter { $0 != "highlighted" && $0 != "강조" } ?? []
    }

    private func activity(_ id: String, _ app: XCUIApplication) -> XCUIElement {
        element("activity-\(id)", app)
    }

    private func button(_ name: String, _ app: XCUIApplication) -> XCUIElement {
        app.buttons["unit-a-\(name)"]
    }

    private func element(_ name: String, _ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: "unit-a-\(name)").firstMatch
    }

    private func attach(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
