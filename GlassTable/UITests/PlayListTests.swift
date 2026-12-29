// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import XCTest

/// Play is a list like Learn (owner, 2026-10-18, P2·A with D2·c/D2·d pictures): the open
/// table alone under "Continue", then the three ways to start, then "Look back", and
/// "About the styles" as a link at the bottom.
final class PlayListTests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    func testENNoOpenTableListsTheModesWithoutContinue() { empty("en") }
    func testKONoOpenTableListsTheModesWithoutContinue() { empty("ko") }
    func testENOpenQuickGameShowsItsHandAndCards() { openQuick("en", ax: false) }
    func testKOOpenQuickGameShowsItsHandAndCards() { openQuick("ko", ax: false) }
    func testENAXOpenQuickGameStacksAndReachesEveryRow() { openQuick("en", ax: true) }
    func testKOAXOpenQuickGameStacksAndReachesEveryRow() { openQuick("ko", ax: true) }
    func testENEachRowOpensItsDestination() { destinations("en") }
    func testKOEachRowOpensItsDestination() { destinations("ko") }
    func testENLongTableBetweenHandsShowsNoCards() { longBetweenHands("en") }
    func testKOLongTableBetweenHandsShowsNoCards() { longBetweenHands("ko") }

    /// D75: Quick start deals at once, hides each computer's style and reveals one on a tap.
    func testENQuickStartDealsAtOnceAndASeatTapRevealsItsStyle() { quickStart("en") }
    func testKOQuickStartDealsAtOnceAndASeatTapRevealsItsStyle() { quickStart("ko") }
    /// D79: the long table offers a place to stop after every twentieth hand.
    func testRestCardOffersToKeepPlayingOrStop() {
        let result = launch("ko", ax: false, ["GT_TEST_STORE_ID": UUID().uuidString, "GT_TEST_FIRST_LESSON": "0",
            "GT_DEMO_TAB": "play", "GT_DEMO_PRACTICE": "1", "GT_DEMO_FREE_PHASE": "result"])
        let next = result.buttons["free-next-hand"]
        XCTAssertTrue(next.waitForExistence(timeout: 20))
        next.waitForStableFrame()
        let nextHand = next.frame, resultPanel = result.descendants(matching: .any)["free-dock"].frame
        result.terminate()
        let app = launch("ko", ax: false, ["GT_TEST_STORE_ID": UUID().uuidString, "GT_TEST_FIRST_LESSON": "0",
            "GT_DEMO_TAB": "play", "GT_DEMO_PRACTICE": "1", "GT_DEMO_FREE_PHASE": "rest"])
        XCTAssertTrue(app.staticTexts["free-rest-title"].waitForExistence(timeout: 20))
        XCTAssertEqual(app.staticTexts["free-rest-title"].label, "여기서 쉬어 가도 좋아요")
        let summary = app.buttons["free-rest-summary"]
        XCTAssertTrue(summary.label.hasPrefix("이 테이블에서 핸드 20개"), summary.label)
        XCTAssertTrue(app.buttons["free-rest-continue"].exists)
        XCTAssertFalse(app.buttons["free-next-hand"].exists, "The rest card stands in for Next hand")
        // The panel is sized to this card, so neither action needs a scroll.
        let body = app.scrollViews["free-rest-body"].frame, stop = app.buttons["free-rest-stop"].frame
        XCTAssertLessThanOrEqual(stop.maxY, body.maxY + 1, "Stop here is cut off: \(stop) in \(body)")
        // Keep playing takes the place Next hand had in the result.
        let keepPlaying = app.buttons["free-rest-continue"].frame
        XCTAssertEqual(stop.minY, keepPlaying.minY, accuracy: 0.5, "The faces line up; the amber one has an edge below")
        XCTAssertLessThan(stop.maxX, keepPlaying.minX)
        XCTAssertEqual(keepPlaying.minY, nextHand.minY, accuracy: 1)
        XCTAssertEqual(app.descendants(matching: .any)["free-dock"].frame.height, resultPanel.height, accuracy: 1,
                       "The rest card must not cover more of the table than the result it follows")
        app.buttons["free-rest-stop"].tap()
        XCTAssertTrue(app.buttons["play-continue"].waitForExistence(timeout: 10) || app.buttons["play-quick"].exists)
    }

    /// The hands the rest card counts are one tap away, and closing them returns to the card.
    func testKORestCardOpensTheHandsWorthAnotherLook() { restHands("ko", ax: false) }
    func testENRestCardOpensTheHandsWorthAnotherLook() { restHands("en", ax: false) }
    func testKOAX5RestCardOpensTheHandsWorthAnotherLook() { restHands("ko", ax: true) }

    private func restHands(_ language: String, ax: Bool) {
        let ko = language == "ko"
        let app = launch(language, ax: ax, ["GT_TEST_STORE_ID": UUID().uuidString, "GT_TEST_FIRST_LESSON": "0",
            "GT_DEMO_TAB": "play", "GT_DEMO_PRACTICE": "1", "GT_DEMO_FREE_PHASE": "rest"])
        let summary = app.buttons["free-rest-summary"]
        XCTAssertTrue(summary.waitForExistence(timeout: 20))
        XCTAssertTrue(summary.label.contains(ko ? "돌아볼 만한 핸드 3개 보기" : "See 3 hands worth another look"), summary.label)
        let body = app.scrollViews["free-rest-body"]
        for _ in 0..<8 where !summary.isHittable { body.swipeUp() }
        summary.tap()
        let list = app.scrollViews["quick-game-scroll"]
        XCTAssertTrue(list.waitForExistence(timeout: 5))
        let hands = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'archive-hand-'"))
        XCTAssertEqual(hands.count, 3)
        let first = hands.element(boundBy: 0)
        for _ in 0..<8 where !first.isHittable { list.swipeUp() }
        XCTAssertGreaterThanOrEqual(first.frame.height, 44)
        attach(app, "\(language)-\(ax ? "ax5" : "large")-rest-hands")
        first.tap()
        // The review opens on the choice that put the hand on the list.
        let verdict = app.staticTexts["free-review-verdict"]
        XCTAssertTrue(verdict.waitForExistence(timeout: 5))
        XCTAssertEqual(verdict.label, ko ? "초보자 차트는 다른 선택을 권해요."
                                         : "Risky: the chart suggests another choice.")
        XCTAssertFalse(app.buttons["free-review-next-hand"].exists, "A past hand deals nothing")
        attach(app, "\(language)-\(ax ? "ax5" : "large")-rest-hand-review")
        app.buttons["free-progress-close"].tap()
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        app.buttons["quick-game-close"].tap()
        XCTAssertTrue(app.buttons["free-rest-continue"].waitForExistence(timeout: 5))
        XCTAssertTrue(summary.exists, "Closing the list returns to the rest card")
    }

    func testAX5RestCardReachesBothActions() {
        let app = launch("ko", ax: true, ["GT_TEST_STORE_ID": UUID().uuidString, "GT_TEST_FIRST_LESSON": "0",
            "GT_DEMO_TAB": "play", "GT_DEMO_PRACTICE": "1", "GT_DEMO_FREE_PHASE": "rest"])
        let body = app.scrollViews["free-rest-body"]
        XCTAssertTrue(body.waitForExistence(timeout: 20))
        let keepPlaying = app.buttons["free-rest-continue"]
        let stop = app.buttons["free-rest-stop"]
        for button in [keepPlaying, stop] {
            for _ in 0..<8 where !button.isHittable { body.swipeUp() }
            XCTAssertTrue(button.isHittable, button.identifier)
        }
        attach(app, "ko-ax5-rest-actions")
        stop.tap()
        XCTAssertTrue(app.buttons["play-continue"].waitForExistence(timeout: 10) || app.buttons["play-quick"].exists)
    }

    /// D75: "New game" on the finished card opens setup with the game just played; Play's
    /// "Set up a table" link keeps the defaults.
    func testNewGameFromAFinishedGameOpensSetupPrefilledWithThatGame() {
        let app = launch("en", ax: false, ["GT_TEST_STORE_ID": UUID().uuidString, "GT_TEST_FIRST_LESSON": "0",
            "GT_DEMO_TAB": "play", "GT_DEMO_PLAY_FINISHED": "1", "GT_DEMO_PLAYERS": "3"])
        let newGame = app.buttons["play-finished-new-game"]
        XCTAssertTrue(newGame.waitForExistence(timeout: 60))
        XCTAssertTrue(app.buttons["play-quick"].exists, "Quick start is available after finishing")
        XCTAssertTrue(app.buttons["play-custom"].exists, "Default setup is available after finishing")
        reveal(newGame, in: app)
        newGame.tap()
        XCTAssertTrue(app.buttons["table-start"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["player-count-3"].isSelected, "Three players, as played")
        XCTAssertFalse(app.buttons["player-count-4"].isSelected)
        XCTAssertTrue(app.buttons["game-length-quick"].isSelected)
        XCTAssertTrue(app.buttons["seat-style-1"].label.contains("Selective"), app.buttons["seat-style-1"].label)
        XCTAssertTrue(app.buttons["seat-style-2"].label.contains("Caller"), app.buttons["seat-style-2"].label)
        XCTAssertFalse(app.buttons["seat-style-3"].exists)
        attach(app, "en-setup-prefilled")
    }

    func testSetUpATableLinkKeepsTheDefaults() {
        let app = launch("en", ax: false, ["GT_TEST_STORE_ID": UUID().uuidString, "GT_TEST_FIRST_LESSON": "0",
                                           "GT_DEMO_TAB": "play"])
        let custom = app.buttons["play-custom"]
        XCTAssertTrue(custom.waitForExistence(timeout: 15))
        reveal(custom, in: app)
        custom.tap()
        XCTAssertTrue(app.buttons["table-start"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["player-count-4"].isSelected)
        XCTAssertTrue(app.buttons["seat-style-1"].label.contains("Casual"), app.buttons["seat-style-1"].label)
    }

    private func quickStart(_ language: String) {
        let ko = language == "ko"
        let app = launch(language, ax: false, ["GT_TEST_STORE_ID": UUID().uuidString, "GT_TEST_FIRST_LESSON": "0",
                                               "GT_DEMO_TAB": "play"])
        XCTAssertTrue(app.buttons["play-quick"].waitForExistence(timeout: 15))
        app.buttons["play-quick"].tap()
        XCTAssertFalse(app.buttons["table-start"].waitForExistence(timeout: 2), "Quick start skips setup")
        closeTableGuide(in: app)
        XCTAssertTrue(app.descendants(matching: .any)["practice-table"].waitForExistence(timeout: 10))
        let seat = app.descendants(matching: .any)["practice-1"]
        XCTAssertTrue(seat.waitForExistence(timeout: 10))
        XCTAssertTrue(seat.label.contains(ko ? "스타일은 숨겨져 있어요" : "Style hidden"), seat.label)
        seat.tap()
        XCTAssertFalse(seat.label.contains(ko ? "스타일은 숨겨져 있어요" : "Style hidden"), seat.label)
        XCTAssertTrue(seat.label.contains(ko ? "스타일: " : "Style: "), seat.label)
        XCTAssertTrue(app.descendants(matching: .any)["practice-2"].label.contains(ko ? "스타일은 숨겨져 있어요" : "Style hidden"))
        attach(app, "\(language)-quick-start-hidden-styles")
    }

    func testCancelingSetupFromTableReturnsToTheSameHand() {
        let app = launch("en", ax: false, ["GT_TEST_STORE_ID": UUID().uuidString,
            "GT_TEST_FIRST_LESSON": "0", "GT_DEMO_TAB": "play", "GT_DEMO_PLAY_OPEN": "6"])
        let resume = app.buttons["play-continue"]
        XCTAssertTrue(resume.waitForExistence(timeout: 15))
        resume.tap()
        closeTableGuide(in: app)
        let title = app.staticTexts["free-table-title"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        let hand = title.label
        let menu = app.buttons["free-game-menu"]
        menu.tap()
        app.buttons["Set up a new table"].tap()
        let back = app.buttons["Back to table"]
        XCTAssertTrue(back.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["game-length-quick"].isSelected)
        back.tap()
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        XCTAssertEqual(title.label, hand)
    }

    private func empty(_ language: String) {
        let ko = language == "ko"
        let app = launch(language, ax: false, ["GT_TEST_STORE_ID": UUID().uuidString, "GT_TEST_FIRST_LESSON": "0",
                                               "GT_DEMO_TAB": "play"])
        let quick = app.buttons["play-quick"]
        XCTAssertTrue(quick.waitForExistence(timeout: 15))
        XCTAssertTrue(app.staticTexts[ko ? "플레이" : "Play"].exists)
        XCTAssertFalse(app.buttons["play-continue"].exists, "No open table, no Continue row")
        XCTAssertFalse(app.staticTexts[ko ? "이어하기" : "Continue"].exists)
        XCTAssertTrue(app.staticTexts[ko ? "다른 방법" : "Other ways to play"].exists)
        XCTAssertTrue(quick.label.hasPrefix(ko ? "빠른 게임 시작" : "Start a quick game"), quick.label)
        XCTAssertTrue(app.buttons["play-custom"].exists)
        XCTAssertEqual(app.buttons["play-custom"].label, ko ? "테이블 직접 만들기" : "Set up a table")
        let long = app.buttons["play-long"]
        XCTAssertEqual(long.label, ko ? "긴 테이블, 각자 100칩. 그만할 때까지 계속해요. 여기서는 선택을 채점하지 않아요."
                                      : "Long table, 100 chips each. Play until you stop. Choices aren't graded.")
        let graded = app.buttons["play-graded"]
        XCTAssertEqual(graded.label, ko ? "1:1 채점 연습, 선택할 때마다 바로 평가를 받아요. 기록은 레슨 진도와 따로 남아요."
                                        : "Graded 1:1 practice, Get feedback on each choice. Kept apart from lesson progress.")
        XCTAssertLessThan(quick.frame.maxY, long.frame.minY + 1)
        XCTAssertLessThan(long.frame.maxY, graded.frame.minY + 1)
        XCTAssertFalse(app.buttons["play-quick-history"].exists, "Nothing saved, nothing to look back on")
        XCTAssertFalse(app.staticTexts[ko ? "돌아보기" : "Look back"].exists)
        let styles = app.buttons["play-style-guide"]
        XCTAssertTrue(styles.exists)
        XCTAssertEqual(styles.label, ko ? "스타일 자세히 보기" : "About the styles")
        XCTAssertLessThan(graded.frame.maxY, styles.frame.minY)
        attach(app, "\(language)-large-play-empty")
    }

    private func openQuick(_ language: String, ax: Bool) {
        let ko = language == "ko"
        let app = launch(language, ax: ax, ["GT_TEST_STORE_ID": UUID().uuidString, "GT_TEST_FIRST_LESSON": "0",
                                            "GT_DEMO_TAB": "play", "GT_DEMO_PLAY_OPEN": "6"])
        let row = app.buttons["play-continue"]
        XCTAssertTrue(row.waitForExistence(timeout: 30))
        XCTAssertTrue(app.staticTexts[ko ? "이어하기" : "Continue"].exists)
        // Six hands are played first; a hand that settles before the learner acts is skipped too.
        let hand = handNumber(row.label, ko: ko)
        XCTAssertGreaterThanOrEqual(hand, 7, row.label)
        XCTAssertTrue(row.label.hasPrefix(ko ? "빠른 게임 · 4명, 10핸드 중 \(hand)번째예요."
                                              : "Quick game · 4 players, Hand \(hand) of 10."), row.label)
        XCTAssertTrue(row.label.contains(ko ? "내 카드 " : "Your cards: "), "A dealt hand names its cards: \(row.label)")
        let action = app.buttons["play-continue-action"]
        XCTAssertTrue(action.exists)
        XCTAssertEqual(action.label, ko ? "이어서, 빠른 게임 · 4명" : "Continue, Quick game · 4 players")
        // The open table leads; the ways to start a new one follow it.
        XCTAssertLessThan(row.frame.maxY, app.buttons["play-new-setup"].frame.minY)
        let window = app.windows.firstMatch.frame
        if ax {
            XCTAssertGreaterThan(action.frame.width, window.width * 0.6, "At AX sizes the action spans the row")
            XCTAssertGreaterThan(action.frame.minY, row.frame.minY, "At AX sizes the action sits under the text")
        } else {
            XCTAssertTrue(row.isHittable && action.isHittable)
            XCTAssertLessThan(action.frame.maxY, app.tabBars.firstMatch.frame.minY)
        }
        attach(app, "\(language)-\(ax ? "ax5" : "large")-play-open")
        let history = app.buttons["play-quick-history"]
        reveal(history, in: app)
        XCTAssertTrue(history.label.hasPrefix(ko ? "게임 돌아보기, 저장된 게임 1개." : "Game review, 1 saved game."),
                      history.label)
        let styles = app.buttons["play-style-guide"]
        reveal(styles, in: app)
        XCTAssertLessThan(history.frame.maxY, styles.frame.minY)
        XCTAssertLessThan(styles.frame.maxY, app.tabBars.firstMatch.frame.minY + 1, "The last link clears the tab bar")
        attach(app, "\(language)-\(ax ? "ax5" : "large")-play-open-bottom")
    }

    private func destinations(_ language: String) {
        let ko = language == "ko"
        let app = launch(language, ax: false, ["GT_TEST_STORE_ID": UUID().uuidString, "GT_TEST_FIRST_LESSON": "0",
                                               "GT_DEMO_TAB": "play", "GT_DEMO_PLAY_OPEN": "6"])
        let row = app.buttons["play-continue"]
        XCTAssertTrue(row.waitForExistence(timeout: 30))
        let table = app.descendants(matching: .any)["practice-table"]
        let hand = handNumber(row.label, ko: ko)

        // Continue: the open table, from the row and from its action.
        for id in ["play-continue", "play-continue-action"] {
            app.buttons[id].tap()
            closeTableGuide(in: app)
            XCTAssertTrue(table.waitForExistence(timeout: 10), id)
            XCTAssertTrue(app.staticTexts[ko ? "네 명 · 핸드 \(hand)/10" : "Four players · Hand \(hand) of 10"].exists,
                          "The row opens the same table, at the same hand")
            app.buttons[ko ? "닫기" : "Close"].firstMatch.tap()
            XCTAssertTrue(row.waitForExistence(timeout: 5))
        }

        // Graded 1:1 practice pushes the graded table.
        app.buttons["play-graded"].tap()
        let back = app.buttons[ko ? "플레이로" : "Back to Play"]
        XCTAssertTrue(back.waitForExistence(timeout: 5))
        back.tap()
        XCTAssertTrue(row.waitForExistence(timeout: 5))

        // Game review opens the saved games.
        let history = app.buttons["play-quick-history"]
        reveal(history, in: app)
        history.tap()
        XCTAssertTrue(app.staticTexts["quick-game-coverage"].waitForExistence(timeout: 5))
        app.buttons["quick-game-close"].tap()
        XCTAssertTrue(row.waitForExistence(timeout: 5))

        // About the styles opens the style guide.
        let styles = app.buttons["play-style-guide"]
        reveal(styles, in: app)
        styles.tap()
        XCTAssertTrue(app.buttons["opponent-nit"].waitForExistence(timeout: 5))
        app.buttons[ko ? "닫기" : "Close"].firstMatch.tap()
        XCTAssertTrue(styles.waitForExistence(timeout: 5))

        let pausedLabel = row.label
        let setup = app.buttons["play-new-setup"]
        reveal(setup, in: app)
        setup.tap()
        let start = app.buttons["table-start"]
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["game-length-quick"].isSelected)
        XCTAssertTrue(app.buttons["player-count-4"].isSelected)
        let capture = XCTAttachment(screenshot: app.screenshot())
        capture.name = "\(language)-replacement-setup"
        capture.lifetime = .keepAlways
        add(capture)

        start.tap()
        let confirm = app.buttons[ko ? "새 테이블로 시작" : "Start new table"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        let cancel = app.buttons[ko ? "취소" : "Cancel"]
        if cancel.exists { cancel.tap() }
        else if app.otherElements["PopoverDismissRegion"].exists { app.otherElements["PopoverDismissRegion"].tap() }
        else { app.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.1)).tap() }
        XCTAssertTrue(confirm.waitForNonExistence(timeout: 5))
        app.buttons[ko ? "플레이로" : "Back to Play"].tap()
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertEqual(row.label, pausedLabel)

        reveal(setup, in: app)
        setup.tap()
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        app.buttons["game-length-long"].tap()
        start.tap()
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()
        XCTAssertTrue(table.waitForExistence(timeout: 10))
        app.buttons[ko ? "닫기" : "Close"].firstMatch.tap()
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertTrue(row.label.hasPrefix(ko ? "긴 테이블" : "Long table"))
    }

    /// A settled hand waits for the next deal, so the row shows no cards to name.
    private func longBetweenHands(_ language: String) {
        let ko = language == "ko"
        let store = UUID().uuidString
        let app = launch(language, ax: false, ["GT_TEST_STORE_ID": store, "GT_TEST_FIRST_LESSON": "0",
                                               "GT_DEMO_TAB": "play", "GT_DEMO_PRACTICE": "1"])
        let fold = app.buttons["free-fold"]
        let enabled = expectation(for: NSPredicate(format: "exists == true AND isEnabled == true"), evaluatedWith: fold)
        wait(for: [enabled], timeout: 20)
        fold.tap()
        XCTAssertTrue(app.buttons["free-next-hand"].waitForExistence(timeout: 20))
        app.terminate()
        app.launchEnvironment = ["GT_TEST_STORE_ID": store, "GT_TEST_FIRST_LESSON": "0", "GT_DEMO_TAB": "play"]
        app.launch()
        let row = app.buttons["play-continue"]
        XCTAssertTrue(row.waitForExistence(timeout: 15))
        XCTAssertEqual(row.label, ko ? "긴 테이블 · 4명, 지금 1번째 핸드예요."
                                     : "Long table · 4 players, You're on hand 1.")
        XCTAssertFalse(app.buttons["play-quick-history"].exists, "A long table saves no games to review")
        attach(app, "\(language)-large-play-long-between-hands")
    }

    // MARK: Helpers

    /// The hand number the Continue row names, or 0.
    private func handNumber(_ label: String, ko: Bool) -> Int {
        let pattern = ko ? "(?<=10핸드 중 )[0-9]+" : "(?<=Hand )[0-9]+(?= of 10)"
        return label.range(of: pattern, options: .regularExpression).flatMap { Int(label[$0]) } ?? 0
    }

    private func launch(_ language: String, ax: Bool, _ environment: [String: String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(\(language))", "-AppleLocale", language == "ko" ? "ko_KR" : "en_US",
                               "-glassTable.language", language == "ko" ? "korean" : "english"]
        app.launchArguments += ["-UIPreferredContentSizeCategoryName",
                                ax ? "UICTContentSizeCategoryAccessibilityXXXL" : "UICTContentSizeCategoryL"]
        app.launchEnvironment = environment
        app.launch()
        return app
    }

    private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        let tabTop = app.tabBars.firstMatch.frame.minY
        for _ in 0..<12 {
            if element.exists, element.isHittable, element.frame.maxY <= tabTop { return }
            app.swipeUp()
        }
        XCTFail("\(element) is not reachable above the tab bar")
    }

    private func closeTableGuide(in app: XCUIApplication) {
        let close = app.buttons["free-info-close"]
        guard close.waitForExistence(timeout: 3) else { return }
        for _ in 0..<6 where !close.isHittable { app.swipeUp() }
        close.tap()
    }

    private func attach(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
