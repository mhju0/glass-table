import XCTest

final class NumericalRevealFlowTests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    func testEnglishLightReveals() { reveals(code: "en", appearance: "light") }
    func testEnglishDarkReveals() { reveals(code: "en", appearance: "dark") }
    func testKoreanLightReveals() { reveals(code: "ko", appearance: "light") }
    func testKoreanDarkReveals() { reveals(code: "ko", appearance: "dark") }

    func testRevealGrabberTapTargetIsFullHeight() {
        let app = application(code: "en", appearance: "light", environment: ["GT_DEMO_CONCEPT": "callFold"])
        app.launch()
        let call = app.buttons["callfold-call"]
        XCTAssertTrue(call.waitForExistence(timeout: 20))
        call.tap()
        let grabber = app.buttons["reveal-sheet-toggle"]
        XCTAssertTrue(grabber.waitForExistence(timeout: 10))
        XCTAssertEqual(grabber.label, "Hide explanation")
        XCTAssertGreaterThanOrEqual(grabber.frame.height, smallestTapTarget, "Grabber tap target: \(grabber.frame)")
        grabber.tap()
        XCTAssertTrue(app.buttons["Show explanation"].waitForExistence(timeout: 5))
    }

    /// The panel follows a drag from anywhere on it, and a drag presses nothing.
    func testDraggingTheRevealFoldsAndUnfoldsIt() {
        let app = application(code: "en", appearance: "light", environment: ["GT_DEMO_CONCEPT": "callFold"])
        app.launch()
        let call = app.buttons["callfold-call"]
        XCTAssertTrue(call.waitForExistence(timeout: 20))
        call.tap()
        let grabber = app.buttons["reveal-sheet-toggle"]
        XCTAssertTrue(grabber.waitForExistence(timeout: 10))
        XCTAssertEqual(grabber.label, "Hide explanation")
        let explanation = app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS %@", "Your share, including ties")).firstMatch
        let next = app.buttons["Next question"].firstMatch
        XCTAssertTrue(explanation.waitForExistence(timeout: 5))
        // The short drags run from one edge of the grabber to the other. It reaches above the panel,
        // and a tap on it would undo them.
        for (start, height, distance, label) in [
            (grabber, 0.5, 80, "Show explanation"), (grabber, 0.5, -80, "Hide explanation"),
            (grabber, 0.1, 36, "Show explanation"), (grabber, 0.9, -36, "Hide explanation"),
            (explanation, 0.5, 80, "Show explanation"), (next, 0.5, -80, "Hide explanation")
        ] as [(XCUIElement, CGFloat, CGFloat, String)] {
            grabber.waitForStableFrame()
            start.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: height))
                .slowDrag(by: CGVector(dx: 0, dy: distance))
            XCTAssertTrue(grabber.wait(for: \.label, toEqual: label, timeout: 5),
                          "A drag by \(distance) from \(start) leaves the panel at \(grabber.label)")
        }
        XCTAssertTrue(next.exists, "The answered question stays")
        XCTAssertFalse(call.exists)
    }

    private func application(code: String, appearance: String, environment: [String: String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(\(code))", "-glassTable.language", code == "ko" ? "korean" : "english", "-appAppearance", appearance]
        app.launchEnvironment = environment.merging(["GT_TEST_STORE_ID": UUID().uuidString,
            "GT_TEST_FIRST_LESSON": "0", "GT_DEMO_SEED": "1"]) { _, value in value }
        return app
    }

    private func reveals(code: String, appearance: String) {
        let app = application(code: code, appearance: appearance, environment: ["GT_DEMO_CONCEPT": "callFold"])
        app.launch()
        let call = app.buttons["callfold-call"]
        XCTAssertTrue(call.waitForExistence(timeout: 20))
        // The price is on the button, as it is at the practice table.
        XCTAssertNotNil(call.label.range(of: code == "ko" ? #"^콜 \d+(칩|bb)$"# : #"^Call \d+(bb)?$"#,
                                         options: .regularExpression), call.label)
        XCTAssertTrue(call.isHittable)
        call.tap()
        let explanation = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@",
            code == "ko" ? "무승부까지 합친 내 몫" : "Your share, including ties")).firstMatch
        XCTAssertTrue(explanation.waitForExistence(timeout: 10))
        let next = app.buttons[code == "ko" ? "다음 문제" : "Next question"].firstMatch
        for _ in 0..<5 {
            if next.isHittable && explanation.isHittable { break }
            // Keep the reveal at rest when the next question becomes reachable.
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.72))
                .slowDrag(by: CGVector(dx: 0, dy: -app.frame.height * 0.32))
        }
        next.waitForStableFrame()
        XCTAssertTrue(explanation.isHittable)
        XCTAssertTrue(next.isHittable)
        XCTAssertTrue(next.isEnabled)
        capture(app, name: "call-fold-reveal-\(code)-\(appearance)")
        next.tap()
        XCTAssertTrue(call.waitForExistence(timeout: 10))
        app.terminate()

        let example = application(code: code, appearance: appearance,
            environment: ["GT_DEMO_NODE": "u2-evCall", "GT_DEMO_BEAT": "3"])
        example.launch()
        let check = example.buttons["walkthrough-next"]
        XCTAssertTrue(check.waitForExistence(timeout: 20))
        XCTAssertEqual(check.label, code == "ko" ? "예시 확인" : "Check example")
        check.tap()
        let detail = example.staticTexts.matching(NSPredicate(format: "label CONTAINS %@",
            code == "ko" ? "콜이에요." : "on average.")).firstMatch
        XCTAssertTrue(detail.waitForExistence(timeout: 10))
        XCTAssertEqual(check.label, code == "ko" ? "다음" : "Next")
        XCTAssertTrue(check.isHittable)
        capture(example, name: "ev-example-explanation-\(code)-\(appearance)")
        check.tap()
        XCTAssertTrue(example.staticTexts[code == "ko" ? "이번 한 판의 결과는 상관없어요" : "This hand's result doesn't matter"].waitForExistence(timeout: 5))
        example.terminate()
    }

    private func capture(_ app: XCUIApplication, name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
