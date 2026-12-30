import XCTest

final class FreeDockFlowTests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    private func tableApp() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launchEnvironment = ["GT_TEST_STORE_ID": UUID().uuidString,
                                 "GT_TEST_FIRST_LESSON": "0", "GT_DEMO_LANGUAGE": "en",
                                 "GT_DEMO_TAB": "play", "GT_DEMO_PRACTICE": "1"]
        app.launch()
        let fold = app.buttons["free-fold"]
        XCTAssertTrue(fold.waitForExistence(timeout: 15))
        let ready = expectation(for: NSPredicate(format: "isEnabled == true"), evaluatedWith: fold)
        wait(for: [ready], timeout: 20)
        return app
    }

    func testFixedSlotsCancelPressAndPreserveHeightThroughRaiseAndFold() {
        let app = tableApp()
        let dock = app.descendants(matching: .any)["free-dock"]
        let fold = app.buttons["free-fold"]
        let call = app.buttons["free-call"]
        let raise = app.buttons["free-raise"]
        XCTAssertEqual(fold.label, "Fold, Give up")
        XCTAssertEqual(call.label, "Call, Match the bet, 2")
        XCTAssertEqual(raise.label, "Raise, Bet more")
        XCTAssertEqual(fold.frame.height, 87, accuracy: 0.5)
        XCTAssertEqual(call.frame.height, 87, accuracy: 0.5)
        XCTAssertEqual(raise.frame.height, 87, accuracy: 0.5)
        XCTAssertLessThan(fold.frame.midX, call.frame.midX)
        XCTAssertLessThan(call.frame.midX, raise.frame.midX)
        // The dock fits each face and grows up from the bottom, so the buttons sit right
        // under the turn row and come back to the same place (D65).
        let bottom = dock.frame.maxY
        let turnHeight = dock.frame.height
        let pot = app.descendants(matching: .any)["table-pot"]
        let potOnTurn = pot.frame.midY
        let slots = fold.frame
        // The table shows the pot and the Call button its price, so the turn row repeats
        // neither on screen and still speaks both (D85).
        let status = app.descendants(matching: .any)["free-table-status"]
        XCTAssertFalse(app.descendants(matching: .any)["free-turn-facts"].exists)
        let beforeDrag = status.value as? String
        XCTAssertEqual(beforeDrag?.contains("To call 2 chips, pot"), true, beforeDrag ?? "nil")
        XCTAssertLessThan(fold.frame.minY - status.frame.maxY, 30,
                          "No empty band between the turn row and the buttons")
        fold.press(forDuration: 0.2, thenDragTo: status)
        let enabled = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isEnabled == true"), object: fold)
        let settled = XCTWaiter.wait(for: [enabled], timeout: 3)
        XCTAssertEqual(settled, .completed, "Sliding off must leave the same decision available")
        XCTAssertEqual(status.value as? String, beforeDrag, "The drag must not change the pot or call price")
        XCTAssertFalse(app.buttons["free-next-hand"].exists)
        raise.tap()
        XCTAssertTrue(app.buttons["free-raise-cancel"].waitForExistence(timeout: 5))
        XCTAssertEqual(dock.frame.maxY, bottom, accuracy: 0.5)
        app.buttons["free-raise-cancel"].tap()
        fold.waitForStableFrame()
        XCTAssertEqual(fold.frame.minY, slots.minY, accuracy: 0.5, "Cancel puts the buttons back where they were")
        fold.press(forDuration: 0.9)
        XCTAssertEqual(dock.frame.maxY, bottom, accuracy: 0.5)
        // Observe settled dock geometry; replay acceleration is a separate interaction.
        let next = app.buttons["free-next-hand"]
        XCTAssertTrue(next.waitForExistence(timeout: 15))
        next.waitForStableFrame()
        XCTAssertEqual(dock.frame.maxY, bottom, accuracy: 0.5)
        XCTAssertEqual(dock.frame.height, turnHeight, accuracy: 0.5, "The result must not cover more of the table")
        XCTAssertEqual(pot.frame.midY, potOnTurn, accuracy: 1, "The pot and the shared cards stay put when a hand ends")
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "fixed-height-result"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// D85: skipping ahead stands where Hint was, so the panel keeps its size while the others
    /// finish a hand the learner folded. The replay is held still to measure it.
    func testWatchingAFoldedHandEndKeepsThePanelsSize() {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR"]
        app.launchEnvironment = ["GT_TEST_STORE_ID": UUID().uuidString, "GT_TEST_FIRST_LESSON": "0",
                                 "GT_DEMO_LANGUAGE": "ko", "GT_DEMO_TAB": "play", "GT_DEMO_PRACTICE": "1",
                                 "GT_DEMO_FREE_MOTION": "fold", "GT_DEMO_FREE_MOTION_MANUAL": "1",
                                 "GT_DEMO_FREE_MOTION_START": "winners"]
        app.launch()
        let skip = app.buttons["free-skip-result"]
        XCTAssertTrue(skip.waitForExistence(timeout: 20))
        let dock = app.descendants(matching: .any)["free-dock"]
        dock.waitForStableFrame()
        let watching = dock.frame
        let pot = app.descendants(matching: .any)["table-pot"]
        let potWhileWatching = pot.frame.midY
        XCTAssertGreaterThanOrEqual(skip.frame.height, smallestTapTarget)
        XCTAssertLessThanOrEqual(skip.frame.maxY, app.buttons["free-fold"].frame.minY + 0.5)
        app.buttons["motion-start"].tap()
        let next = app.buttons["free-next-hand"]
        XCTAssertTrue(next.waitForExistence(timeout: 20))
        next.waitForStableFrame()
        XCTAssertEqual(dock.frame.maxY, watching.maxY, accuracy: 0.5)
        XCTAssertEqual(dock.frame.height, watching.height, accuracy: 0.5, "The result must not cover more of the table")
        XCTAssertEqual(pot.frame.midY, potWhileWatching, accuracy: 1, "The pot and the shared cards stay put when a hand ends")
        XCTAssertEqual(pot.label, "팟 2칩", "The label keeps the size of the pot that was won")
    }

    func testCheckingKeepsDisabledFoldSlot() {
        let app = tableApp()
        let deadline = Date().addingTimeInterval(45)
        while Date() < deadline {
            let check = app.buttons["free-check"]
            if check.exists && check.isEnabled { break }
            if app.buttons["free-next-hand"].exists { break }
            let call = app.buttons["free-call"]
            if call.exists && call.isEnabled {
                call.tap()
                RunLoop.current.run(until: Date().addingTimeInterval(0.5))
            } else {
                RunLoop.current.run(until: Date().addingTimeInterval(0.25))
            }
        }
        let check = app.buttons["free-check"]
        XCTAssertTrue(check.exists && check.isEnabled)
        XCTAssertEqual(check.label, "Check, Pass for free")
        XCTAssertTrue(app.buttons["free-fold"].exists)
        XCTAssertFalse(app.buttons["free-fold"].isEnabled)
        XCTAssertTrue(app.buttons["free-raise"].exists)
    }

    func testHintButtonOpensTheHintAboveTheActions() {
        let app = tableApp()
        let show = app.buttons["free-hint-show"]
        XCTAssertTrue(show.label.contains("Hint"))
        let status = app.descendants(matching: .any)["free-table-status"]
        XCTAssertEqual((status.value as? String)?.contains("pot"), true)
        show.tap()
        let hint = app.descendants(matching: .any)["free-hint"]
        XCTAssertTrue(hint.waitForExistence(timeout: 5))
        XCTAssertLessThan(hint.frame.maxY, app.buttons["free-fold"].frame.minY + 0.5)
    }

    /// D85: at table sizes every seat names its own hand, so the dock needs no list and no
    /// scrolling, and its two buttons share a row. The whole table stays in view above it.
    func testNormalResultIsToldOnTheTableAboveOneRowOfActions() {
        let hands = ["en": ["Folded", " high", "One pair", "Two pair", "Three of a kind", "Straight",
                            "Flush", "Full house", "Four of a kind"],
                     "ko": ["폴드", "하이", "원 페어", "투 페어", "트리플", "스트레이트", "플러시", "풀하우스", "포카드"]]
        for (code, phase) in [("en", "result-tie"), ("ko", "result-tie"), ("ko", "result-all-in")] {
            let app = fixtureApp(phase: phase, code: code, ready: "free-next-hand")
            let dock = app.descendants(matching: .any)["free-dock"]
            let next = app.buttons["free-next-hand"], other = app.buttons["free-change-table"]
            next.waitForStableFrame()
            XCTAssertFalse(app.scrollViews["free-result-prose"].exists)
            XCTAssertFalse(app.descendants(matching: .any)["free-result-rank-0"].exists)
            for seat in 0..<4 {
                let place = app.otherElements["practice-\(seat)"]
                XCTAssertTrue(hands[code]!.contains { place.label.contains($0) }, "Seat \(seat) must say how it finished: \(place.label)")
                XCTAssertLessThanOrEqual(place.frame.maxY, dock.frame.minY + 0.5, "Seat \(seat) must stay above the dock")
            }
            let net = app.staticTexts["free-table-net"]
            XCTAssertTrue(net.exists)
            XCTAssertLessThan(net.frame.maxY, app.buttons["free-review"].frame.minY, "The chips sit in the dock's header")
            XCTAssertEqual(app.buttons["free-review"].frame.midY, app.buttons["free-rerun"].frame.midY, accuracy: 0.5)
            XCTAssertEqual(other.frame.minY, next.frame.minY, accuracy: 0.5, "The faces line up; the amber one has an edge below")
            XCTAssertLessThan(other.frame.maxX, next.frame.minX)
            XCTAssertTrue(other.isHittable && next.isHittable)
            let screenshot = XCTAttachment(screenshot: app.screenshot())
            screenshot.name = "result-on-the-table-\(code)-\(phase)"
            screenshot.lifetime = .keepAlways
            add(screenshot)
            if phase == "result-tie" {
                let breakdown = app.buttons[code == "ko" ? "팟 내역" : "Pot breakdown"]
                XCTAssertTrue(breakdown.isHittable, "A split pot explains who took what")
                breakdown.tap()
                XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", code == "ko" ? "메인 팟" : "Main pot"))
                    .firstMatch.waitForExistence(timeout: 5))
                next.waitForStableFrame()
                XCTAssertTrue(next.isHittable, "Opening the breakdown keeps the next hand in reach")
            } else {
                other.tap()
                XCTAssertTrue(app.buttons["table-start"].waitForExistence(timeout: 10), "New table returns to setup")
            }
            app.terminate()
        }
    }

    func testResultProseScrollsWithoutMovingActionsAtAX5() {
        let app = fixtureApp(phase: "result-tie", accessibility: true, ready: "free-next-hand")
        let next = app.buttons["free-next-hand"]
        let body = app.scrollViews["free-result-body"]
        XCTAssertTrue(app.staticTexts["free-table-net"].exists)
        let nextBefore = next.frame
        let prose = app.scrollViews["free-result-prose"]
        bring(prose, into: body)
        XCTAssertGreaterThanOrEqual(prose.frame.minY, body.frame.minY - 0.5)
        XCTAssertLessThanOrEqual(prose.frame.maxY, body.frame.maxY + 0.5)
        next.waitForStableFrame()
        let nextAtProse = next.frame
        let first = prose.descendants(matching: .any)["free-result-rank-0"].firstMatch
        let last = prose.descendants(matching: .any)["free-result-rank-3"].firstMatch
        XCTAssertTrue(prose.buttons["Pot breakdown"].exists)
        XCTAssertTrue(first.exists && last.exists)
        let needsScroll = last.frame.maxY > prose.frame.maxY + 0.5
        let before = last.frame.minY
        for _ in 0..<12 where last.frame.maxY > prose.frame.maxY + 0.5 {
            let travel = max(24, min(prose.frame.height - 30, last.frame.maxY - prose.frame.maxY + 8))
            prose.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85)).slowDrag(by: CGVector(dx: 0, dy: -travel))
            last.waitForStableFrame()
        }
        if needsScroll {
            XCTAssertLessThan(last.frame.minY, before, "The bounded ranks must scroll")
        }
        XCTAssertLessThanOrEqual(last.frame.maxY, prose.frame.maxY + 0.5)
        next.waitForStableFrame()
        XCTAssertEqual(next.frame.minY, nextAtProse.minY, accuracy: 0.5,
                       "Scrolling winner prose must not move the actions")
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "result-prose-scrolled-ax5"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        bring(next, into: body)
        XCTAssertGreaterThanOrEqual(next.frame.minY, body.frame.minY - 0.5)
        XCTAssertLessThanOrEqual(next.frame.maxY, body.frame.maxY + 0.5)
        let nextCapture = XCTAttachment(screenshot: app.screenshot())
        nextCapture.name = "result-next-control-ax5"
        nextCapture.lifetime = .keepAlways
        add(nextCapture)
        XCTAssertTrue(next.isHittable)
        let lastAction = app.buttons["free-change-table"]
        bring(lastAction, into: body)
        XCTAssertTrue(lastAction.isHittable)
        XCTAssertGreaterThanOrEqual(lastAction.frame.minY, body.frame.minY - 0.5)
        XCTAssertLessThanOrEqual(lastAction.frame.maxY, body.frame.maxY + 0.5,
                                 "The full last result action remains reachable")
        print("Result reach: body=\(body.frame), prose=\(prose.frame), last=\(lastAction.frame), initialNext=\(nextBefore)")
        let lastCapture = XCTAttachment(screenshot: app.screenshot())
        lastCapture.name = "result-last-controls-ax5"
        lastCapture.lifetime = .keepAlways
        add(lastCapture)
    }

    /// Drags the result body slowly until `target` sits fully inside it, waiting for each
    /// drag to settle. Drags run at the body's trailing margin so the prose scroll inside
    /// it does not take the pan.
    private func bring(_ target: XCUIElement, into body: XCUIElement) {
        for _ in 0..<30 {
            target.waitForStableFrame()
            let frame = target.frame, viewport = body.frame
            if frame.minY >= viewport.minY - 0.5, frame.maxY <= viewport.maxY + 0.5 { return }
            let up = frame.maxY > viewport.maxY
            let distance = up ? frame.maxY - viewport.maxY + 8 : viewport.minY - frame.minY + 8
            // A 24pt drag that starts just above Next hand tapped it on a GitHub runner (the
            // recording shows the press, then the demo's "Couldn't apply" alert). Longer
            // drags from the same spot scrolled cleanly, so move at least 60pt when the
            // target still fits; the loop corrects any overshoot.
            let floor = max(24, min(60, viewport.height - frame.height - 16))
            let amount = max(floor, min(viewport.height - 60, distance + 2))
            let startY = up ? min(viewport.maxY - 5, max(viewport.minY + 5, frame.minY - 5)) : viewport.minY + 5
            body.coordinate(withNormalizedOffset: .zero)
                .withOffset(CGVector(dx: viewport.width * 0.97, dy: startY - viewport.minY))
                .slowDrag(by: CGVector(dx: 0, dy: up ? -amount : amount))
        }
        target.waitForStableFrame()
    }

    private func fixtureApp(phase: String?, code: String = "en", accessibility: Bool = false,
                            ready: String = "free-fold") -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(\(code))", "-glassTable.language",
                               code == "ko" ? "korean" : "english"]
        if accessibility {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        }
        app.launchEnvironment = ["GT_TEST_STORE_ID": UUID().uuidString,
            "GT_TEST_FIRST_LESSON": "0", "GT_DEMO_TAB": "play", "GT_DEMO_PRACTICE": "1"]
        if let phase { app.launchEnvironment["GT_DEMO_FREE_PHASE"] = phase }
        app.launch()
        XCTAssertTrue(app.buttons[ready].waitForExistence(timeout: 15))
        return app
    }

    func testNormalSlotWidthsAndCentersStayFixedForCallAndAllIn() {
        var baseline: [CGRect] = []
        for phase in [nil, "all-in-call", "short-all-in"] as [String?] {
            let app = fixtureApp(phase: phase)
            let slots = [app.buttons["free-fold"], app.buttons["free-call"], app.buttons["free-raise"]]
            XCTAssertTrue(slots[1].waitForExistence(timeout: 5))
            let frames = slots.map(\.frame)
            print("Free dock normal slots \(phase ?? "call"): \(frames)")
            if baseline.isEmpty { baseline = frames }
            for (index, frame) in frames.enumerated() {
                XCTAssertEqual(frame.width, baseline[index].width, accuracy: 0.5)
                XCTAssertEqual(frame.midX, baseline[index].midX, accuracy: 0.5)
                XCTAssertEqual(frame.height, 87, accuracy: 0.5)
            }
            app.terminate()
        }
    }

    func testAX5ShowsTheFullCallPriceAndPotAboveTheActions() {
        let app = fixtureApp(phase: nil, code: "ko", accessibility: true)
        let call = app.buttons["free-call"]
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isEnabled == true"), object: call)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 20), .completed)
        let header = app.scrollViews["free-turn-content"]
        XCTAssertTrue(header.waitForExistence(timeout: 5))
        let facts = app.descendants(matching: .any)["free-turn-facts"]
        XCTAssertTrue(facts.exists)
        facts.waitForStableFrame()
        XCTAssertGreaterThanOrEqual(facts.frame.minY, header.frame.minY - 0.5)
        XCTAssertLessThanOrEqual(facts.frame.maxY, header.frame.maxY + 0.5)
        XCTAssertTrue(call.isHittable)
    }

    func testAX5DragFromFoldKeepsTheDecisionAvailable() {
        let app = fixtureApp(phase: "all-in-call", accessibility: true)
        let fold = app.buttons["free-fold"]
        let facts = app.descendants(matching: .any)["free-turn-facts"]
        let before = facts.label
        XCTAssertTrue(fold.isEnabled)
        let scroll = app.scrollViews["free-dock-content"]
        let viewport = scroll.exists ? scroll.frame : app.windows.firstMatch.frame
        let original = fold.frame
        let visible = viewport.intersection(original)
        XCTAssertGreaterThan(visible.height, 20)
        let start = app.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: visible.midX, dy: visible.midY))
        for distance: CGFloat in [11, 100] {
            let end = start.withOffset(CGVector(dx: 0, dy: -distance))
            start.press(forDuration: 0.2, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.3)
            XCTAssertTrue(fold.isEnabled, "A \(distance)-point drag from Fold must cancel the press")
            XCTAssertEqual(facts.label, before)
            XCTAssertFalse(app.buttons["free-next-hand"].exists)
        }
        if scroll.exists {
            XCTAssertLessThan(fold.frame.minY, original.minY, "The dock pan still scrolls")
        }
    }

    func testAXKODockSlotsAndBarsRemainReachable() { verifyAXDock(code: "ko") }
    func testAXENDockSlotsAndBarsRemainReachable() { verifyAXDock(code: "en") }

    private func verifyAXDock(code: String) {
        for phase in ["computer", "dealing", "runout", "all-in-call", "short-all-in"] {
            let app = fixtureApp(phase: phase, code: code, accessibility: true)
            let scroll = app.scrollViews["free-dock-content"]
            let pinned = app.scrollViews["free-turn-content"].exists
            let viewport = pinned ? app.descendants(matching: .any)["free-dock"] : scroll
            XCTAssertTrue(viewport.exists)
            if phase == "short-all-in" {
                let previous = app.staticTexts["free-previous-action"]
                XCTAssertTrue(previous.exists)
                XCTAssertTrue(previous.label.contains("80"), previous.label)
                XCTAssertTrue(app.descendants(matching: .any)["free-turn-facts"].label.contains("20"))
            }
            if code == "en", ["all-in-call", "short-all-in"].contains(phase) {
                let hint = app.buttons["free-hint-show"].staticTexts["Hint"]
                XCTAssertTrue(hint.exists)
                XCTAssertLessThan(hint.frame.height, 70, "Hint must stay one complete word")
            }
            let middle = app.buttons["free-call"].exists ? app.buttons["free-call"] : app.buttons["free-check"]
            let slots = [app.buttons["free-fold"], middle, app.buttons["free-raise"]]
            for slot in slots {
                XCTAssertLessThanOrEqual(slot.frame.height, viewport.frame.height,
                                         "A complete action slot must fit inside the dock viewport")
                var visible = false
                for _ in 0..<8 {
                    let visibleFrame = viewport.frame
                    let frame = slot.frame
                    if frame.minY >= visibleFrame.minY - 0.5, frame.maxY <= visibleFrame.maxY + 0.5 {
                        visible = true
                        break
                    }
                    if pinned { break }
                    let travelLimit = min(80, visibleFrame.height / 2 - 8)
                    let delta = frame.minY < visibleFrame.minY
                        ? -min(travelLimit, max(24, visibleFrame.minY - frame.minY + 8))
                        : min(travelLimit, max(24, frame.maxY - visibleFrame.maxY + 8))
                    print("Free dock AX drag \(code) \(phase) \(slot.identifier): slot=\(frame), viewport=\(visibleFrame), delta=\(delta)")
                    let start = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
                    start.press(forDuration: 0.05,
                                thenDragTo: start.withOffset(CGVector(dx: 0, dy: -delta)),
                                withVelocity: .slow, thenHoldForDuration: 0.5)
                    RunLoop.current.run(until: Date().addingTimeInterval(0.5))
                }
                XCTAssertTrue(visible, "\(code) \(phase) \(slot.identifier): \(slot.frame), viewport \(viewport.frame)")
                print("Free dock AX reachable \(code) \(phase) \(slot.identifier): slot=\(slot.frame), viewport=\(viewport.frame)")
                if phase == "all-in-call", slot.identifier == "free-fold" {
                    let capture = XCTAttachment(screenshot: app.screenshot())
                    capture.name = "AX-dock-\(code)-\(phase)-fold-fully-visible"
                    capture.lifetime = .keepAlways
                    add(capture)
                    let hierarchy = XCTAttachment(string: app.debugDescription)
                    hierarchy.name = "AX-dock-\(code)-\(phase)-fold-hierarchy"
                    hierarchy.lifetime = .keepAlways
                    add(hierarchy)
                }
            }
            print("Free dock AX \(code) \(phase): slots=\(slots.map(\.frame)), viewport=\(viewport.frame)")
            let capture = XCTAttachment(screenshot: app.screenshot())
            capture.name = "AX-dock-\(code)-\(phase)-full-slots"
            capture.lifetime = .keepAlways
            add(capture)
            app.terminate()
        }
    }

}
