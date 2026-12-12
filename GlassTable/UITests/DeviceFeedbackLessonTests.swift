import XCTest

final class DeviceFeedbackLessonTests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }
    func testEnglishLightPositionExampleFinishes() { example("en", "light", false) }
    func testKoreanDarkPositionExampleFinishesAX5() { example("ko", "dark", true) }
    private func example(_ code: String, _ appearance: String, _ ax: Bool) {
        let app = XCUIApplication()
        app.launchEnvironment = ["GT_TEST_STORE_ID": UUID().uuidString, "GT_DEMO_SEED": "1",
                                 "GT_DEMO_REPLAY": "position"]
        app.launchArguments = ["-glassTable.language", code == "ko" ? "korean" : "english", "-appAppearance", appearance]
        if ax { app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"] }
        app.launch()
        XCTAssertTrue(app.buttons["walkthrough-next"].waitForExistence(timeout: 8))
        snapshot(app, "position-intro-\(code)-\(appearance)")
        // Position orientation reuses index zero. Its spoken step changes on each
        // transition, while the practice reveal changes only the action label.
        let header = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'walkthrough-step-'")).firstMatch
        let next = app.buttons["walkthrough-next"]
        func advance(_ control: XCUIElement) {
            XCTAssertTrue(header.waitForExistence(timeout: 10))
            let step = header.label
            let action = next.label
            tap(control, app)
            let changed = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                header.exists && next.exists && (header.label != step || next.label != action)
            }, object: nil)
            XCTAssertEqual(XCTWaiter.wait(for: [changed], timeout: 10), .completed, step)
        }
        advance(next)
        advance(app.buttons["walkthrough-previous"])
        for _ in 0..<40 {
            if next.label == (code == "ko" ? "예시 마치기" : "Finish example") {
                snapshot(app, "position-last-\(code)-\(appearance)")
                tap(next, app)
                XCTAssertTrue(next.waitForNonExistence(timeout: 5))
                snapshot(app, "position-return-\(code)-\(appearance)")
                app.terminate()
                return
            }
            advance(next)
        }
        XCTFail("Worked example did not finish")
    }
    private func tap(_ element: XCUIElement, _ app: XCUIApplication) {
        XCTAssertTrue(element.waitForExistence(timeout: 10))
        for _ in 0..<12 where !element.isHittable { app.swipeUp() }
        element.waitForStableFrame()
        XCTAssertTrue(element.isEnabled && element.isHittable)
        element.tap()
    }
    private func snapshot(_ app: XCUIApplication, _ name: String) {
        let item = XCTAttachment(screenshot: app.screenshot()); item.name = name; item.lifetime = .keepAlways; add(item)
    }
}
