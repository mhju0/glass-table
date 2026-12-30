// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import XCTest

/// Run it again (D84): a finished showdown is dealt out again from any earlier street.
final class HandRerunFlowTests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    func testKoreanResultRunsAgainFromEveryStreetWithoutMovingTheFelt() {
        let app = result("result-all-in", language: "ko")
        app.buttons["free-rerun"].tap()
        let title = app.staticTexts["rerun-title"]
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        XCTAssertEqual(title.label, "보드 다시 깔아 보기")
        // The learner's last choice was the all-in before the flop, so the page starts there.
        let preflop = app.buttons["rerun-street-preflop"]
        XCTAssertTrue(preflop.isSelected)
        expect(app.staticTexts["rerun-basis"], "공용 카드를 1,000번 새로 깐 결과")
        expect(app.staticTexts["rerun-headline"], "1,000번 .*이겨요\\.|1,000번 .*져요\\.|1,000번 .*무승부예요\\.")
        expect(app.staticTexts["rerun-placement"], "이번 판.*예요\\.|.*이번 판뿐이에요\\.")
        XCTAssertEqual(app.descendants(matching: .any)["rerun-board"].value as? String, "다섯 장 모두 새로 깔아요")
        expect(app.descendants(matching: .any)["rerun-legend"], "이겨요 [\\d,]+, 무승부 [\\d,]+, 져요 [\\d,]+")
        let felt = app.descendants(matching: .any)["rerun-table"]
        felt.waitForStableFrame()
        let before = felt.frame
        attach(app, "ko-rerun-preflop")

        for (street, basis) in [("flop", "턴과 리버로 나올 수 있는 \\d+가지"), ("turn", "리버로 나올 수 있는 \\d+장")] {
            app.buttons["rerun-street-\(street)"].tap()
            expect(app.staticTexts["rerun-basis"], basis)
            XCTAssertTrue(app.buttons["rerun-street-\(street)"].isSelected)
            XCTAssertFalse(preflop.isSelected)
            felt.waitForStableFrame()
            XCTAssertEqual(felt.frame.minY, before.minY, accuracy: 0.5, "Changing the street must not move the felt")
            XCTAssertEqual(felt.frame.height, before.height, accuracy: 0.5)
            attach(app, "ko-rerun-\(street)")
        }
        XCTAssertTrue(app.descendants(matching: .any)["rerun-rivers"].exists)
        app.buttons["rerun-close"].tap()
        let next = app.buttons["free-next-hand"]
        XCTAssertTrue(title.waitForNonExistence(timeout: 5))
        XCTAssertTrue(next.isHittable)
    }

    func testEnglishLargestTextReachesEveryLineOfTheRerun() {
        let app = result("result-review", language: "en", largestText: true)
        let rerun = app.buttons["free-rerun"]
        let dock = app.scrollViews["free-result-body"]
        for _ in 0..<8 where !rerun.isHittable || rerun.frame.maxY > dock.frame.maxY {
            dock.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.8))
                .slowDrag(by: CGVector(dx: 0, dy: -140))
        }
        rerun.tap()
        XCTAssertTrue(app.staticTexts["rerun-title"].waitForExistence(timeout: 10))
        let window = app.windows.firstMatch.frame
        for id in ["rerun-street-preflop", "rerun-street-flop", "rerun-street-turn", "rerun-headline",
                   "rerun-placement", "rerun-board", "rerun-basis", "rerun-legend", "rerun-note"] {
            let line = app.descendants(matching: .any)[id]
            for _ in 0..<14 where !line.exists || line.frame.maxY > window.maxY - 20 {
                app.scrollViews["rerun-content"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.75))
                    .slowDrag(by: CGVector(dx: 0, dy: -220))
            }
            line.waitForStableFrame()
            XCTAssertTrue(line.exists, id)
            XCTAssertLessThanOrEqual(line.frame.maxY, window.maxY, "\(id) must scroll fully into view")
            XCTAssertGreaterThanOrEqual(line.frame.minX, window.minX, id)
            XCTAssertLessThanOrEqual(line.frame.maxX, window.maxX, "\(id) must not run off the side")
        }
        attach(app, "en-rerun-largest-text-end")
        app.buttons["rerun-close"].tap()
        XCTAssertTrue(app.staticTexts["rerun-title"].waitForNonExistence(timeout: 5))
    }

    func testReviewEndingRunsTheSameHandAgainAndReturns() {
        let app = result("result-review", language: "en")
        app.buttons["free-review"].tap()
        revealHandReviewDetails(in: app).tap()
        let next = app.buttons["coach-next"]
        let done = app.buttons["coach-done"]
        XCTAssertTrue(app.staticTexts["coach-progress"].waitForExistence(timeout: 5))
        let row = app.buttons["coach-rerun"]
        for _ in 0..<12 where next.exists {
            XCTAssertFalse(row.exists, "The other cards belong to the ending page")
            next.tap()
        }
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        for _ in 0..<10 where !row.exists || row.frame.maxY > done.frame.minY - 8 { app.swipeUp() }
        row.waitForStableFrame()
        row.tap()
        XCTAssertTrue(app.staticTexts["rerun-title"].waitForExistence(timeout: 10))
        expect(app.staticTexts["rerun-headline"], "You .+\\.|No card left lets you win\\.")
        attach(app, "en-rerun-from-review")
        app.buttons["rerun-close"].tap()
        XCTAssertTrue(app.staticTexts["rerun-title"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(done.isHittable, "Closing returns to the page it was opened from")
    }

    func testHandThatEndedInAFoldHasNothingToRunAgain() {
        let app = result("result-fold", language: "en")
        XCTAssertTrue(app.buttons["free-review"].exists)
        XCTAssertFalse(app.buttons["free-rerun"].exists)
    }

    private func result(_ phase: String, language: String, largestText: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(\(language))",
                               "-AppleLocale", language == "ko" ? "ko_KR" : "en_US"]
        if largestText {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        }
        app.launchEnvironment = ["GT_TEST_STORE_ID": UUID().uuidString, "GT_TEST_FIRST_LESSON": "0",
                                 "GT_DEMO_LANGUAGE": language, "GT_DEMO_TAB": "play", "GT_DEMO_PRACTICE": "1",
                                 "GT_DEMO_FREE_PHASE": phase]
        app.launch()
        XCTAssertTrue(app.buttons["free-review"].waitForExistence(timeout: 20))
        return app
    }

    /// Waits for the whole label, because counting finishes shortly after the page opens.
    private func expect(_ element: XCUIElement, _ pattern: String, file: StaticString = #filePath, line: UInt = #line) {
        let matches = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == true AND label MATCHES %@", pattern), object: element)
        XCTAssertEqual(XCTWaiter.wait(for: [matches], timeout: 15), .completed,
                       "Expected \(pattern), got \(element.exists ? element.label : "nothing")", file: file, line: line)
    }

    private func attach(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
