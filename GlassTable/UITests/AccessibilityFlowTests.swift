// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import XCTest

final class AccessibilityFlowTests: XCTestCase {
    private let accessibilityXXXL = [
        "-UIPreferredContentSizeCategoryName",
        "UICTContentSizeCategoryAccessibilityXXXL",
    ]

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testFreeTableKO2SeatsStayReachableAtAccessibilityXXXL() { verifyFreeTableSeats(code: "ko", players: 2) }
    func testFreeTableKO3SeatsStayReachableAtAccessibilityXXXL() { verifyFreeTableSeats(code: "ko", players: 3) }
    func testFreeTableKO4SeatsStayReachableAtAccessibilityXXXL() { verifyFreeTableSeats(code: "ko", players: 4) }
    func testFreeTableEN2SeatsStayReachableAtAccessibilityXXXL() { verifyFreeTableSeats(code: "en", players: 2) }
    func testFreeTableEN3SeatsStayReachableAtAccessibilityXXXL() { verifyFreeTableSeats(code: "en", players: 3) }
    func testFreeTableEN4SeatsStayReachableAtAccessibilityXXXL() { verifyFreeTableSeats(code: "en", players: 4) }

    func testFreeTableKOTitleKeepsGrowingThroughAccessibilityXXXL() { verifyFreeTableTitleGrowth(code: "ko") }
    func testFreeTableENTitleKeepsGrowingThroughAccessibilityXXXL() { verifyFreeTableTitleGrowth(code: "en") }

    private func verifyFreeTableTitleGrowth(code: String) {
        let setting = code == "ko" ? "korean" : "english"
        let title = code == "ko" ? "네 명 · 1번째 핸드" : "Four players · Hand 1"
        var heights: [CGFloat] = []
        for category in ["UICTContentSizeCategoryL", "UICTContentSizeCategoryAccessibilityM",
                         "UICTContentSizeCategoryAccessibilityXXXL"] {
            let app = XCUIApplication()
            app.launchArguments = ["-AppleLanguages", "(\(code))", "-glassTable.language", setting,
                                   "-UIPreferredContentSizeCategoryName", category]
            app.launchEnvironment = ["GT_TEST_STORE_ID": UUID().uuidString, "GT_DEMO_TAB": "play",
                "GT_DEMO_PRACTICE": "1", "GT_DEMO_PLAYERS": "4"]
            app.launch()
            let header = app.staticTexts[title]
            XCTAssertTrue(header.waitForExistence(timeout: 15))
            XCTAssertEqual(app.staticTexts.matching(NSPredicate(format: "label == %@", title)).count, 1,
                           "The hand-count title must remain one accessible StaticText")
            XCTAssertTrue(app.buttons[code == "ko" ? "닫기" : "Close"].firstMatch.isHittable)
            // Replay changes the menu's enabled actions. Open it on the settled hand.
            let fold = app.buttons["free-fold"]
            let settled = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                fold.exists && fold.isEnabled
            }, object: nil)
            XCTAssertEqual(XCTWaiter.wait(for: [settled], timeout: 20), .completed)
            let menus = app.buttons.matching(identifier: "free-game-menu")
            let menu = app.buttons["free-game-menu"]
            let glyphs = menu.images.matching(identifier: "ellipsis")
            let menuLabel = code == "ko" ? "게임 메뉴" : "Game menu"
            // The virtual Menu Button and its glyph expose different hit targets across runtimes.
            // Check the actual scoped surface, then prove the same semantic Menu opens.
            func isOnscreen(_ frame: CGRect) -> Bool {
                frame.width > 0 && frame.height > 0 && app.frame.contains(frame)
            }
            let ready = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                guard menus.count == 1, menu.exists, menu.label == menuLabel, menu.isEnabled,
                      glyphs.count == 1 else { return false }
                let glyph = glyphs.element
                let frame = glyph.frame
                guard glyph.exists, isOnscreen(frame) else { return false }
                let menuReady = menu.isHittable && isOnscreen(menu.frame)
                let glyphCenter = CGPoint(x: frame.midX, y: frame.midY)
                let glyphReady = glyph.isHittable && isOnscreen(menu.frame) && menu.frame.contains(glyphCenter)
                return menuReady || glyphReady
            }, object: nil)
            let readiness = XCTWaiter.wait(for: [ready], timeout: 10)
            if readiness != .completed { captureMenuFailure(app, code: code, category: category) }
            XCTAssertEqual(readiness, .completed, "The identified Menu and scoped ellipsis must become ready")
            XCTAssertEqual(menus.count, 1)
            XCTAssertEqual(menu.label, menuLabel)
            XCTAssertTrue(menu.exists && menu.isEnabled)
            XCTAssertEqual(glyphs.count, 1)
            let glyph = glyphs.element
            XCTAssertTrue(glyph.exists && isOnscreen(glyph.frame))
            let usesMenu = menu.isHittable && isOnscreen(menu.frame)
            let activationSurface = usesMenu ? menu : glyph
            XCTAssertTrue(activationSurface.isHittable && isOnscreen(activationSurface.frame))
            if !usesMenu {
                let glyphCenter = CGPoint(x: glyph.frame.midX, y: glyph.frame.midY)
                XCTAssertTrue(isOnscreen(menu.frame) && menu.frame.contains(glyphCenter))
            }
            print("Free table menu \(code) \(category): \(menu.frame), surface=\(usesMenu ? "menu" : "ellipsis"), wrapperHittable=\(menu.isHittable), glyph=\(glyph.frame), glyphHittable=\(glyph.isHittable)")
            menu.tap()
            let endGame = app.buttons[code == "ko" ? "게임 마치기" : "End game"]
            let newGame = app.buttons[code == "ko" ? "새 테이블 만들기" : "Set up a new table"]
            let popup = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                endGame.exists && newGame.exists
            }, object: nil)
            let opened = XCTWaiter.wait(for: [popup], timeout: 5)
            if opened != .completed { captureMenuFailure(app, code: code, category: category) }
            XCTAssertEqual(opened, .completed, "Both expected game menu actions must appear")
            let popupCapture = XCTAttachment(screenshot: app.screenshot())
            popupCapture.name = "free-table-menu-open-\(code)-\(category)"
            popupCapture.lifetime = .keepAlways
            add(popupCapture)
            print("Free table popup \(code) \(category): end=\(endGame.frame), new=\(newGame.frame)")
            let viewport = app.frame
            // AX menus scroll. The last action's frame can extend well below
            // the visible popup. Use the enclosing surface, away from system edges.
            let ancestors = app.otherElements.containing(.button, identifier: "free-menu-quest")
            guard let surface = ancestors.allElementsBoundByIndex.first(where: {
                $0.frame.width < viewport.width && $0.frame.contains(app.buttons["free-menu-quest"].frame)
            }) else {
                captureMenuFailure(app, code: code, category: category)
                return XCTFail("Missing visible game menu surface")
            }
            surface.waitForStableFrame()
            let popupBounds = surface.frame
            let dismissal = CGPoint(x: viewport.midX, y: (popupBounds.maxY + viewport.maxY - 34) / 2)
            let safeDismissal = viewport.contains(dismissal) && !popupBounds.contains(dismissal)
                && !menu.frame.contains(dismissal)
            if !safeDismissal { captureMenuFailure(app, code: code, category: category) }
            XCTAssertTrue(safeDismissal, "Dismiss outside the visible menu above the home indicator")
            print("Free table menu dismissal \(code) \(category): \(dismissal), popup=\(popupBounds)")
            app.coordinate(withNormalizedOffset: .zero)
                .withOffset(CGVector(dx: dismissal.x - viewport.minX, dy: dismissal.y - viewport.minY))
                .press(forDuration: 0.2)
            let dismissed = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                !endGame.exists && !newGame.exists && header.exists
            }, object: nil)
            // A single accessibility snapshot can take several seconds under
            // load. Allow the three reads to finish without repeating the gesture.
            let restored = XCTWaiter.wait(for: [dismissed], timeout: 20)
            if restored != .completed { captureMenuFailure(app, code: code, category: category) }
            XCTAssertEqual(restored, .completed, "Dismiss without ending or restarting the hand")
            XCTAssertTrue(header.exists)
            heights.append(header.frame.height)
            XCTAssertGreaterThanOrEqual(header.frame.minX, app.frame.minX)
            XCTAssertLessThanOrEqual(header.frame.maxX, app.frame.maxX)
            XCTAssertLessThan(header.frame.maxY, app.descendants(matching: .any)["free-dock"].frame.minY,
                              "The title must leave room for the action dock")
            let capture = XCTAttachment(screenshot: app.screenshot())
            capture.name = "free-table-title-\(code)-\(category)"
            capture.lifetime = .keepAlways
            add(capture)
            print("Free table title \(code) \(category): \(header.frame)")
            app.terminate()
        }
        XCTAssertGreaterThan(heights[2], heights[1] + 1,
                             "The ordinary hand-count title must keep growing from AX1 to AX5")
    }

    private func captureMenuFailure(_ app: XCUIApplication, code: String, category: String) {
        let menus = app.buttons.matching(identifier: "free-game-menu")
        print("Free table menu failure \(code) \(category): count=\(menus.count)")
        if menus.count == 1 {
            let menu = app.buttons["free-game-menu"]
            print("Menu label=\(menu.label), enabled=\(menu.isEnabled), hittable=\(menu.isHittable), frame=\(menu.frame)")
            let glyphs = menu.images.matching(identifier: "ellipsis")
            print("Scoped ellipsis count=\(glyphs.count)")
            if glyphs.count == 1 {
                let glyph = glyphs.element
                print("Ellipsis exists=\(glyph.exists), hittable=\(glyph.isHittable), frame=\(glyph.frame)")
            }
        }
        let hierarchy = XCTAttachment(string: app.debugDescription)
        hierarchy.name = "free-table-menu-failure-hierarchy-\(code)-\(category)"
        hierarchy.lifetime = .keepAlways
        add(hierarchy)
        let matches = XCTAttachment(string: app.buttons.matching(identifier: "free-game-menu").debugDescription)
        matches.name = "free-table-menu-failure-matches-\(code)-\(category)"
        matches.lifetime = .keepAlways
        add(matches)
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "free-table-menu-failure-\(code)-\(category)"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    private func verifyFreeTableSeats(code: String, players: Int) {
        let setting = code == "ko" ? "korean" : "english"
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(\(code))", "-glassTable.language", setting]
            + accessibilityXXXL
        app.launchEnvironment = ["GT_TEST_STORE_ID": UUID().uuidString, "GT_DEMO_TAB": "play",
            "GT_DEMO_PRACTICE": "1", "GT_DEMO_PLAYERS": "\(players)"]
        app.launch()
        let hero = app.otherElements["practice-0"]
        XCTAssertTrue(hero.waitForExistence(timeout: 15))
        if players == 2 {
            XCUIDevice.shared.orientation = .landscapeLeft
            XCTAssertGreaterThan(app.frame.height, app.frame.width, "The free table stays portrait")
            let rotation = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            rotation.name = "free-table-portrait-after-rotation-\(code)"
            rotation.lifetime = .keepAlways
            add(rotation)
            XCUIDevice.shared.orientation = .portrait
        }
        let fold = app.buttons["free-fold"]
        expectation(for: NSPredicate(format: "enabled == true"), evaluatedWith: fold)
        waitForExpectations(timeout: 20)
        let scroll = app.scrollViews.firstMatch
        let names = code == "ko" ? ["두 명", "세 명", "네 명"] : ["Two players", "Three players", "Four players"]
        let title = code == "ko" ? "\(names[players - 2]) · 1번째 핸드" : "\(names[players - 2]) · Hand 1"
        let header = app.staticTexts[title]
        XCTAssertTrue(header.exists)
        let ids = (0..<players).map { "practice-\($0)" }
        let dock = app.descendants(matching: .any)["free-dock"]
        XCTAssertFalse(app.otherElements["practice-empty"].exists, "No placeholder for a seat nobody sits in")
        for id in ids {
            let seat = app.otherElements[id]
            var fullyVisible = false
            for _ in 0..<20 {
                let viewport = scroll.frame
                let top = max(viewport.minY, header.frame.maxY)
                // The table shows through only above the dock.
                let bottom = min(viewport.maxY, dock.frame.minY)
                let frame = seat.frame
                if frame.minY >= top, frame.maxY <= bottom {
                    fullyVisible = true
                    break
                }
                let targetCenter = (top + bottom) / 2
                let delta = min(80, max(-80, frame.midY - targetCenter))
                let startY = (top + bottom) / 2
                let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: startY / app.frame.height))
                let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: (startY - delta) / app.frame.height))
                start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.5)
            }
            XCTAssertTrue(fullyVisible, "\(code) \(players) \(id): seat=\(seat.frame), viewport=\(scroll.frame)")
            print("Free table AX5 \(code) \(players) \(id): seat=\(seat.frame), viewport=\(scroll.frame), chromeBottom=\(header.frame.maxY)")
            if id == "practice-0" {
                XCTAssertTrue(seat.label.contains(code == "ko" ? "남은 칩" : "chips left"), seat.label)
            } else {
                XCTAssertTrue(seat.label.contains(code == "ko" ? "뒷면 카드 2장" : "2 face-down cards"), seat.label)
            }
            let capture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            capture.name = "free-table-seat-AX5-\(code)-\(players)-\(id)"
            capture.lifetime = .keepAlways
            add(capture)
        }
        // At this size the dock scrolls its own content to reach the actions.
        let dockContent = app.scrollViews["free-dock-content"]
        for _ in 0..<6 where !fold.isHittable { dockContent.swipeUp() }
        XCTAssertTrue(fold.isHittable)
        fold.tap()
        XCTAssertTrue(app.buttons["free-next-hand"].waitForExistence(timeout: 20))
        app.terminate()
    }


    func testFreeTableStatusToneKeepsSeatHeightAtAccessibilityXXXL() {
        for (code, setting) in [("ko", "korean"), ("en", "english")] {
            let app = XCUIApplication()
            app.launchArguments = ["-AppleLanguages", "(\(code))", "-glassTable.language", setting]
                + accessibilityXXXL
            app.launchEnvironment = ["GT_TEST_STORE_ID": UUID().uuidString, "GT_DEMO_TAB": "play",
                "GT_DEMO_PRACTICE": "1", "GT_DEMO_PLAYERS": "2"]
            app.launch()
            let computer = app.otherElements["practice-1"]
            XCTAssertTrue(computer.waitForExistence(timeout: 15))
            let fold = app.buttons["free-fold"]
            expectation(for: NSPredicate(format: "enabled == true"), evaluatedWith: fold)
            waitForExpectations(timeout: 20)
            let before = computer.frame.height
            let beforeLabel = computer.label
            fold.tap()
            XCTAssertTrue(app.buttons["free-next-hand"].waitForExistence(timeout: 20))
            let after = computer.frame.height
            print("Seat status stability \(code): before=\(before), after=\(after), labels=\(beforeLabel) → \(computer.label)")
            XCTAssertTrue(computer.label.contains("+"), computer.label)
            XCTAssertEqual(before, after, accuracy: 0.01, "A status/tone change must not move the seat rows")
            app.terminate()
        }
    }

    func testStartingPointCheckIsReachableInBothLanguagesAtAccessibilityXXXL() {
        for (code, setting, newPlayer, skip) in [("ko", "korean", "처음 배워요", "확인 없이 시작하기"),
                                                  ("en", "english", "I'm new to poker", "Start without the check")] {
            let app = XCUIApplication()
            app.launchArguments = ["-AppleLanguages", "(\(code))", "-glassTable.language", setting]
                + accessibilityXXXL
            // The check no longer opens on first launch; it is reached on request.
            app.launchEnvironment = ["GT_TEST_STORE_ID": UUID().uuidString, "GT_TEST_FIRST_LESSON": "0",
                                     "GT_DEMO_PLACEMENT": "1"]
            app.launch()
            let first = app.buttons[newPlayer]
            XCTAssertTrue(first.waitForExistence(timeout: 15))
            attachLearnCapture(app, name: "first-launch-starting-point-top-AX5-\(code)")
            XCTAssertTrue(scrollUntilFullyVisible(first, above: app, in: app))
            XCTAssertTrue(first.isHittable)
            let skipButton = app.buttons[skip]
            XCTAssertTrue(scrollUntilFullyVisible(skipButton, above: app, in: app))
            XCTAssertTrue(skipButton.isHittable)
            attachLearnCapture(app, name: "first-launch-starting-point-bottom-AX5-\(code)")
            skipButton.tap()
            XCTAssertTrue(skipButton.waitForNonExistence(timeout: 5))
            app.terminate()
        }
    }

    private func attachLearnCapture(_ app: XCUIApplication, name: String) {
        let capture = XCTAttachment(screenshot: app.screenshot())
        capture.name = name
        capture.lifetime = .keepAlways
        add(capture)
    }

    func testEquityAnswerCanBeSubmittedAtAccessibilityXXXL() {
        let app = launch(environment: [
            "GT_TEST_STORE_ID": UUID().uuidString,
            "GT_DEMO_SEED": "1",
            "GT_DEMO_NODE": "u2-equitySense",
        ])

        XCTAssertTrue(app.staticTexts["끝까지 가면 이긴 몫과 무승부에서 나눈 몫을 합쳐 몇 %일까요?"]
            .waitForExistence(timeout: 15))
        XCTAssertTrue(app.staticTexts["상대 카드"].exists)

        let submit = app.firstLessonChoice
        XCTAssertTrue(scrollUntilHittable(submit, in: app),
                      "The equity answer choices must remain reachable at AX XXXL.")
        submit.tap()

        let next = app.buttons["다음 문제"]
        XCTAssertTrue(scrollUntilHittable(next, in: app),
                      "The equity reveal and its advance action must remain reachable at AX XXXL.")
    }

    func testShowdownWalkthroughAdvancesAtAccessibilityXXXL() {
        let app = launch(environment: [
            "GT_TEST_STORE_ID": UUID().uuidString,
            "GT_DEMO_NODE": "u1-showdown",
            "GT_DEMO_BEAT": "0",
        ])

        XCTAssertTrue(app.descendants(matching: .any)["walkthrough-step-0"]
            .waitForExistence(timeout: 15))

        // A covered step first reads "예시 확인"; the same control then advances.
        let advance = app.buttons["walkthrough-next"]
        let guided = app.staticTexts["함께 풀기"]
        for tap in 0..<24 where !guided.exists {
            XCTAssertTrue(scrollUntilHittable(advance, in: app),
                          "Walkthrough tap \(tap) must expose its advance action at AX XXXL.")
            advance.tap()
        }

        XCTAssertTrue(app.staticTexts["함께 풀기"].waitForExistence(timeout: 10),
                      "Finishing the example should reach guided practice.")
    }

    func testGuidedHintFloatsWithoutMovingTheQuestionAtAccessibilityXXXL() {
        let app = launch(environment: [
            "GT_TEST_STORE_ID": UUID().uuidString,
            "GT_DEMO_NODE": "u1-showdown",
            "GT_DEMO_STAGE": "together",
        ])

        let title = app.staticTexts["누가 이길까요?"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 15))
        let cue = app.buttons["drill-howto"]
        XCTAssertTrue(cue.exists, "The how-to icon is already in the task header, above its cards")
        XCTAssertFalse(app.otherElements["guided-hint"].exists)
        let frameBeforeHint = title.frame

        XCTAssertFalse(app.buttons["힌트"].exists, "The in-place row is the only help control")
        let row = app.buttons["푸는 방법"]
        XCTAssertTrue(scrollUntilHittable(row, in: app))
        row.tap()
        let sentence = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "가장 높은 5장 조합을 만들고")).firstMatch
        XCTAssertTrue(sentence.waitForExistence(timeout: 5))
        XCTAssertFalse(app.otherElements["guided-hint"].exists, "Help never covers the task as a sheet")
        row.tap()
        XCTAssertFalse(sentence.waitForExistence(timeout: 2))

        XCTAssertTrue(title.waitForExistence(timeout: 5))
        XCTAssertEqual(title.frame.origin.x, frameBeforeHint.origin.x, accuracy: 1)

        let answer = app.buttons["내가 이김"]
        XCTAssertTrue(scrollUntilHittable(answer, in: app),
                      "The answer area must remain reachable after dismissing the hint")
        answer.tap()
        XCTAssertTrue(scrollUntilHittable(app.buttons["다음 문제"], in: app))
    }

    func testTableFoldReachesSummaryAtAccessibilityXXXL() {
        let app = launch(environment: [
            "GT_TEST_STORE_ID": UUID().uuidString,
            "GT_DEMO_TABLE": "tag",
        ])

        let fold = app.buttons["table-fold"]
        XCTAssertTrue(scrollUntilHittable(fold, in: app),
                      "The preflop fold action must remain reachable below the table context at AX XXXL.")
        fold.tap()

        XCTAssertTrue(app.descendants(matching: .any)["table-verdict"].waitForExistence(timeout: 10))
        let next = app.buttons["table-continue"]
        XCTAssertTrue(scrollUntilHittable(next, in: app))
        next.tap()
        XCTAssertTrue(app.staticTexts["승패와 선택의 질은 따로 봐요"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(
            format: "label CONTAINS %@", "EV 손실은 0bb예요"
        )).firstMatch.exists)
        let nextHand = app.buttons["다음 핸드"]
        XCTAssertTrue(scrollUntilHittable(nextHand, in: app),
                      "The complete hand summary must remain scrollable at AX XXXL.")
    }

    func testTableGradeVerdictAndContinueStayReachableAtAccessibilityXXXL() {
        let app = launch(environment: [
            "GT_TEST_STORE_ID": UUID().uuidString,
            "GT_DEMO_TABLE": "tag",
            "GT_DEMO_TABLE_STEP": "2",
        ])

        let verdict = app.descendants(matching: .any)["table-verdict"]
        XCTAssertTrue(scrollUntilHittable(verdict, in: app),
                      "The graded verdict must be reachable at AX XXXL.")
        XCTAssertTrue(scrollUntilHittable(app.buttons["계속"], in: app),
                      "Continue must remain reachable below the explanation at AX XXXL.")
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = "table-grade-continue-ax5"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testTableHeroCardsCanBeFullyExposedOnScreenAtAccessibilityXXXL() {
        let app = launch(environment: [
            "GT_TEST_STORE_ID": UUID().uuidString,
            "GT_DEMO_TABLE": "tag",
        ])

        let hero = app.otherElements["table-hero-cards"]
        XCTAssertTrue(hero.waitForExistence(timeout: 15))
        // The graded table hides the tab bar, so the screen edge is the only bound.
        XCTAssertFalse(app.tabBars.firstMatch.exists)
        XCTAssertTrue(scrollUntilFullyVisible(hero, above: app, in: app),
                      "Both fixed-size hero cards must fit wholly on screen at AX XXXL.")
        XCTAssertGreaterThanOrEqual(hero.frame.minY, app.frame.minY)
        XCTAssertLessThanOrEqual(hero.frame.maxY, app.frame.maxY)
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = "table-hero-cards-fully-visible-ax5"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testDefendRevealExposesSelectedEvidenceAndChartRowsAtAccessibilityXXXL() {
        let app = launch(environment: [
            "GT_TEST_STORE_ID": UUID().uuidString,
            "GT_DEMO_NODE": "u8-defend",
            "GT_DEMO_REVEAL": "1",
        ])

        let evidence = app.descendants(matching: .any)["defend-selected-evidence"]
        XCTAssertTrue(evidence.waitForExistence(timeout: 15))
        XCTAssertTrue(scrollUntilHittable(evidence, in: app),
                      "The hand and its chart action must be reachable before the full grid at AX XXXL.")
        // Below "Plays sometimes" the full chart waits behind one tap.
        let more = app.buttons["전체 차트 보기"]
        XCTAssertTrue(scrollUntilHittable(more, in: app))
        more.tap()
        let chartRow = app.descendants(matching: .any).matching(NSPredicate(
            format: "label BEGINSWITH %@ AND label CONTAINS %@", "A 행.", "AKs"
        )).firstMatch
        XCTAssertTrue(chartRow.waitForExistence(timeout: 5),
                      "VoiceOver must receive the chart's hand-by-hand actions, not one generic label.")
    }

    func testEVRevealLeadsWithRangeEvidenceAndLossEquationAtAccessibilityXXXL() {
        let app = launch(environment: [
            "GT_TEST_STORE_ID": UUID().uuidString,
            "GT_DEMO_NODE": "u6-evLoss",
            "GT_DEMO_REVEAL": "1",
        ])

        let summary = app.staticTexts.matching(NSPredicate(
            format: "label CONTAINS %@ AND label CONTAINS %@", "오픈 ·", "콤보"
        )).firstMatch
        XCTAssertTrue(scrollUntilHittable(summary, in: app),
                      "The exact opponent range used for grading must be readable at AX XXXL.")
        let disclaimer = app.staticTexts["리버에서 어떻게 좁혔는지는 아직 안 따져요"]
        XCTAssertTrue(scrollUntilHittable(disclaimer, in: app))
        let gridRow = app.descendants(matching: .any).matching(NSPredicate(
            format: "label BEGINSWITH %@ AND label CONTAINS %@", "A 행.", "AKs"
        )).firstMatch
        XCTAssertTrue(gridRow.waitForExistence(timeout: 5))
        let evidenceAttachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        evidenceAttachment.name = "ev-range-evidence-ax5"
        evidenceAttachment.lifetime = .keepAlways
        add(evidenceAttachment)
        let equation = app.staticTexts.matching(NSPredicate(
            format: "label BEGINSWITH %@ AND label CONTAINS %@", "최선 EV", "= 손실"
        )).firstMatch
        XCTAssertTrue(scrollUntilHittable(equation, in: app),
                      "The chosen and best EVs must remain readable as a subtraction at AX XXXL.")
        let chosenLabel = app.staticTexts.matching(NSPredicate(
            format: "label BEGINSWITH %@", "선택한 답 ·"
        )).firstMatch
        XCTAssertTrue(chosenLabel.waitForExistence(timeout: 5))
        XCTAssertGreaterThan(chosenLabel.frame.width, chosenLabel.frame.height * 1.5,
                             "The chosen-action label must read horizontally, not one syllable per line.")
        let equationAttachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        equationAttachment.name = "ev-loss-equation-ax5"
        equationAttachment.lifetime = .keepAlways
        add(equationAttachment)
    }

    func testCountKeypadCanOpenAndCollapseAtAccessibilityXXXL() {
        let app = launch(environment: [
            "GT_TEST_STORE_ID": UUID().uuidString,
            "GT_DEMO_LEVEL": "playRegularly",
            "GT_DEMO_NODE": "u2-outs",
        ])

        let answer = app.buttons["답 입력"]
        XCTAssertTrue(scrollUntilHittable(answer, in: app))
        answer.tap()
        let zero = app.buttons["숫자 0"]
        XCTAssertTrue(scrollForwardUntilMaterializedAndHittable(zero, in: app))
        zero.tap()
        let done = app.buttons["입력 완료"]
        XCTAssertTrue(scrollForwardUntilMaterializedAndHittable(done, in: app))
        let expandedAttachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        expandedAttachment.name = "count-keypad-expanded-ax5"
        expandedAttachment.lifetime = .keepAlways
        add(expandedAttachment)
        done.tap()

        let hero = app.descendants(matching: .any)["three-region-hero-cards"]
        XCTAssertTrue(scrollBackwardUntilHittable(hero, in: app))
        XCTAssertTrue(app.buttons["0장"].exists)
        let collapsedAttachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        collapsedAttachment.name = "count-entry-collapsed-after-done-ax5"
        collapsedAttachment.lifetime = .keepAlways
        add(collapsedAttachment)
    }

    func testPolicyReferenceCaveatsRemainReachableAtAccessibilityXXXL() {
        let app = launch(environment: [
            "GT_TEST_STORE_ID": UUID().uuidString,
            "GT_DEMO_TABLE": "tag",
            "GT_DEMO_TABLE_POLICY": "1",
        ])

        XCTAssertTrue(app.staticTexts["선별형 전략과 레인지"].waitForExistence(timeout: 15))
        let rangeSummary = app.descendants(matching: .any)["table-policy-range-summary"]
        XCTAssertTrue(rangeSummary.waitForExistence(timeout: 5))
        XCTAssertTrue(rangeSummary.label.contains("내 3벳에 상대가 폴드했다면 폴드 직전의 레인지를 유지해요"))
        let limits = app.staticTexts.matching(NSPredicate(
            format: "label BEGINSWITH %@", "벳은 남은 스택보다"
        )).firstMatch
        XCTAssertTrue(scrollForwardUntilMaterializedAndHittable(limits, in: app))
        let preflop = app.staticTexts.matching(NSPredicate(
            format: "label BEGINSWITH %@", "프리플랍은 이 표와 별개예요"
        )).firstMatch
        XCTAssertTrue(scrollForwardUntilMaterializedAndHittable(preflop, in: app))
        XCTAssertTrue(preflop.label.contains("상대가 폴드하면 폴드 레인지를 따로 추정하지 않아요"))
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = "table-policy-caveats-ax5"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testTableSetupPlayerCountStacksAndStaysReachableAtAccessibilityXXXL() {
        let app = launch(environment: [
            "GT_TEST_STORE_ID": UUID().uuidString,
            "GT_TEST_FIRST_LESSON": "0",
            "GT_DEMO_TAB": "play",
            "GT_DEMO_PLAY_SETUP": "1",
        ])
        let two = app.buttons["player-count-2"]
        XCTAssertTrue(scrollUntilHittable(two, in: app))
        let three = app.buttons["player-count-3"]
        XCTAssertGreaterThan(three.frame.minY, two.frame.maxY,
                             "At accessibility sizes the counts stack instead of squeezing into three columns.")
        two.tap()
        XCTAssertTrue(two.isSelected)
        XCTAssertFalse(app.buttons["seat-style-2"].exists)
    }

    func testFirstLessonReachesCourseAtAccessibilityXXXL() {
        let app = launch(environment: [
            "GT_TEST_STORE_ID": UUID().uuidString,
            "GT_TEST_FIRST_LESSON": "1",
        ])

        func tap(_ id: String) {
            let element = app.buttons[id]
            XCTAssertTrue(element.waitForExistence(timeout: 15), id)
            XCTAssertTrue(scrollUntilHittable(element, in: app), "\(id) must remain reachable at AX XXXL")
            element.waitForStableFrame()
            element.tap()
        }
        tap("firstLesson.start")
        XCTAssertTrue(app.staticTexts["firstLesson.teachPair.heading"].waitForExistence(timeout: 5))
        tap("firstLesson.next")
        for index in 1...5 {
            XCTAssertTrue(app.staticTexts["비교 \(index)/5"].waitForExistence(timeout: 15),
                          "Opening lesson comparison \(index) must appear after Next")
            tap("firstLesson.choice.0")
            tap("firstLesson.next")
            if index == 2 {
                XCTAssertFalse(app.buttons["firstLesson.finish"].exists)
            }
        }
        tap("firstLesson.next")
        tap("firstLesson.finish")
        tap("unit-a-close")
        app.openStudy()
        tap("learn-basics-start")

        let basicsNext = app.buttons["basics.next"]
        XCTAssertTrue(basicsNext.waitForExistence(timeout: 10))
        XCTAssertTrue(scrollUntilHittable(basicsNext, in: app),
                      "The ladder's action must remain reachable at AX XXXL.")
        basicsNext.tap()
        let choice = app.buttons["basics.choice.flush"]
        XCTAssertTrue(scrollUntilHittable(choice, in: app),
                      "The basics check must remain reachable at AX XXXL.")
        choice.tap()
        let checkNext = app.buttons["basics.check-next"]
        XCTAssertTrue(scrollUntilHittable(checkNext, in: app),
                      "The basics check verdict must remain reachable at AX XXXL.")
        checkNext.tap()
        let kickerChoice = app.buttons["basics.kicker.choice.mine"]
        XCTAssertTrue(scrollUntilHittable(kickerChoice, in: app),
                      "The same-pair check must remain reachable at AX XXXL.")
        kickerChoice.tap()
        let finish = app.buttons["basics.finish"]
        XCTAssertTrue(scrollUntilHittable(finish, in: app),
                      "The basics verdict and course entry must remain reachable at AX XXXL.")
        finish.tap()
        let invitation = app.buttons["guided-hand-invitation-continue"]
        XCTAssertTrue(scrollUntilHittable(invitation, in: app))
        invitation.tap()

        let firstStep = app.descendants(matching: .any)["walkthrough-step-0"]
        XCTAssertTrue(firstStep.waitForExistence(timeout: 10))
        XCTAssertTrue(firstStep.label.contains("누가 이길까요?"))
    }

    func testReminderAndMilestoneShareStayReachableAtAccessibilityXXXL() {
        let settings = launch(environment: [
            "GT_TEST_STORE_ID": UUID().uuidString,
            "GT_DEMO_SEED": "1",
            "GT_DEMO_SETTINGS": "1",
            "GT_DEMO_REMINDER": "on",
        ])
        XCTAssertTrue(scrollUntilHittable(settings.switches["settings-reminder"], in: settings),
                      "The reminder switch must be reachable at AX XXXL.")
        let reminderCapture = XCTAttachment(screenshot: settings.screenshot())
        reminderCapture.name = "settings-reminder-row-AX5-KO"
        reminderCapture.lifetime = .keepAlways
        add(reminderCapture)
        XCTAssertTrue(scrollUntilHittable(settings.datePickers["settings-reminder-time"], in: settings),
                      "The reminder time must be reachable at AX XXXL.")
        settings.terminate()

        let summary = launch(environment: [
            "GT_TEST_STORE_ID": UUID().uuidString,
            "GT_DEMO_SEED": "1",
            "GT_DEMO_NODE": "u2-potOdds",
            "GT_DEMO_SESSION_COMPLETE": "1",
            "GT_DEMO_MILESTONE": "unit",
        ])
        XCTAssertTrue(scrollUntilHittable(summary.buttons["milestone-share"], in: summary),
                      "The share button must be reachable at AX XXXL.")
        XCTAssertTrue(scrollUntilHittable(summary.buttons["완료"], in: summary))
    }

    private func launch(environment: [String: String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR", "-glassTable.language", "korean"]
        app.launchArguments += accessibilityXXXL
        app.launchEnvironment = environment
        app.launch()
        return app
    }

    private func scrollUntilHittable(_ element: XCUIElement, in app: XCUIApplication,
                                     maximumSwipes: Int = 12) -> Bool {
        guard element.waitForExistence(timeout: 15) else { return false }
        for _ in 0...maximumSwipes {
            if element.exists, element.isHittable { return true }
            app.swipeUp()
        }
        return element.exists && element.isHittable
    }

    private func scrollUntilFullyVisible(_ element: XCUIElement, above obstruction: XCUIElement,
                                         in app: XCUIApplication,
                                         maximumSwipes: Int = 12) -> Bool {
        for _ in 0...maximumSwipes {
            guard element.exists, element.frame.minY < bottom(of: obstruction, in: app) else {
                app.swipeUp()
                continue
            }
            let frame = element.frame
            if frame.minY >= app.frame.minY, frame.maxY <= bottom(of: obstruction, in: app) {
                return true
            }
            // Partly in view: a short drag, so it is not flung past the top.
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6))
            start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -120)),
                        withVelocity: .slow, thenHoldForDuration: 0.3)
        }
        let frame = element.frame
        return frame.minY >= app.frame.minY && frame.maxY <= bottom(of: obstruction, in: app)
    }

    /// The lowest y an element may reach: the obstruction's top, or the screen's bottom
    /// when the obstruction is the app itself.
    private func bottom(of obstruction: XCUIElement, in app: XCUIApplication) -> CGFloat {
        obstruction == app ? app.frame.maxY : obstruction.frame.minY
    }

    private func scrollForwardUntilMaterializedAndHittable(_ element: XCUIElement,
                                                            in app: XCUIApplication,
                                                            maximumSwipes: Int = 12) -> Bool {
        for _ in 0...maximumSwipes {
            if element.exists, element.isHittable { return true }
            app.swipeUp()
        }
        return element.exists && element.isHittable
    }

    private func scrollBackwardUntilHittable(_ element: XCUIElement, in app: XCUIApplication,
                                              maximumSwipes: Int = 12) -> Bool {
        for _ in 0...maximumSwipes {
            if element.exists, element.isHittable { return true }
            app.swipeDown()
        }
        return element.exists && element.isHittable
    }

    private func firstButton(prefix: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", prefix)).firstMatch
    }
}
