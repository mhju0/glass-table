import XCTest

final class DeviceFeedbackSettingsTests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }
    func testEnglishLightFeedbackPreferencesPersist() { exercise("en", "light", false) }
    func testKoreanDarkFeedbackPreferencesPersistAX5() { exercise("ko", "dark", true) }

    /// "Tell a friend" sends the App Store link, a finished unit sends its picture.
    func testShareButtonsOpenTheSystemSheet() {
        openShareSheet("settings-share-app", on: ["GT_DEMO_SETTINGS": "1"]).terminate()
        openShareSheet("milestone-share", on: finishedUnit).terminate()
    }

    /// A sheet can open and still hand over nothing, so this one goes on to the receiver.
    func testPictureOfAFinishedUnitReachesFiles() {
        let app = openShareSheet("milestone-share", on: finishedUnit)
        let files = app.cells.matching(NSPredicate(format: "label == 'Save to Files'")).firstMatch
        XCTAssertTrue(files.waitForExistence(timeout: 30), "the sheet does not offer Files")
        for _ in 0..<4 where !files.isHittable { app.swipeUp() }
        files.waitForStableFrame()
        files.tap()
        XCTAssertTrue(app.collectionViews["File View"].waitForExistence(timeout: 60), "Files did not open")
        XCTAssertEqual(app.textFields.firstMatch.value as? String, "2 Items", "the picture and its message")
    }

    private let finishedUnit = ["GT_DEMO_SEED": "1", "GT_DEMO_NODE": "u2-potOdds",
                                "GT_DEMO_SESSION_COMPLETE": "1", "GT_DEMO_MILESTONE": "unit"]

    private func openShareSheet(_ id: String, on page: [String: String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment = page.merging(["GT_TEST_STORE_ID": UUID().uuidString]) { own, _ in own }
        app.launchArguments = ["-AppleLanguages", "(en)", "-glassTable.language", "english"]
        app.launch()
        let share = app.buttons[id]
        app.reveal(share, id)
        share.tap()
        XCTAssertTrue(app.otherElements["ActivityListView"].waitForExistence(timeout: 30), "\(id) opened no sheet")
        return app
    }

    private func exercise(_ code: String, _ appearance: String, _ ax: Bool) {
        let app = XCUIApplication()
        app.launchEnvironment = ["GT_TEST_STORE_ID": UUID().uuidString, "GT_DEMO_SETTINGS": "1"]
        app.launchArguments = ["-AppleLanguages", code == "ko" ? "(ko)" : "(en)",
                               "-glassTable.language", code == "ko" ? "korean" : "english",
                               "-appAppearance", appearance]
        if ax { app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"] }
        app.launch()
        let sound = app.switches["settings-sound"]
        let haptics = app.switches["settings-haptics"]
        XCTAssertTrue(sound.waitForExistence(timeout: 15))
        XCTAssertTrue(haptics.waitForExistence(timeout: 15))
        let expectedSound = (sound.value as? String) == "1" ? "0" : "1"
        let expectedHaptics = (haptics.value as? String) == "1" ? "0" : "1"
        for (element, expected) in [(sound, expectedSound), (haptics, expectedHaptics)] {
            XCTAssertTrue(element.waitForExistence(timeout: 15))
            for _ in 0..<12 {
                if element.isHittable, element.frame.maxY <= app.tabBars.firstMatch.frame.minY { break }
                app.swipeUp()
            }
            element.waitForStableFrame()
            XCTAssertTrue(element.isHittable)
            XCTAssertLessThanOrEqual(element.frame.maxY, app.tabBars.firstMatch.frame.minY)
            // SwiftUI can expose the entire label row as the switch. Tap the
            // trailing control itself in both supported left-to-right locales.
            let frame = element.frame
            let center = element.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 0.5))
                .withOffset(CGVector(dx: -min(25, frame.width / 2), dy: 0))
            // Keep contact through a render frame on loaded simulators.
            XCTAssertTrue(element.isEnabled)
            center.press(forDuration: 0.15)
            let changed = XCTNSPredicateExpectation(
                predicate: NSPredicate(format: "value == %@", expected), object: element)
            XCTAssertEqual(XCTWaiter.wait(for: [changed], timeout: 5), .completed, element.identifier)
        }
        XCTAssertEqual(sound.value as? String, expectedSound)
        XCTAssertEqual(haptics.value as? String, expectedHaptics)
        app.terminate()
        app.launch()
        XCTAssertTrue(sound.waitForExistence(timeout: 15))
        XCTAssertEqual(sound.value as? String, expectedSound)
        XCTAssertEqual(haptics.value as? String, expectedHaptics)
        // Switch away from the launch language and back, so each test covers both
        // directions without a relaunch.
        let english = code == "en"
        switchLanguage(toEnglish: !english, in: app)
        switchLanguage(toEnglish: english, in: app)
        let attachment = XCTAttachment(screenshot: app.screenshot()); attachment.lifetime = .keepAlways
        attachment.name = "settings-\(code)-\(appearance)-\(ax ? "ax5" : "normal")"; add(attachment)
        app.terminate()
    }

    private func capture(_ name: String, _ app: XCUIApplication) {
        let shot = XCTAttachment(screenshot: app.screenshot()); shot.lifetime = .keepAlways
        shot.name = name; add(shot)
    }

    private struct Words {
        let tabs: [String], settings: String, learn: String
        static let english = Words(tabs: ["Learn", "Play", "Settings"],
                                   settings: "Language and display",
                                   learn: "Extra study")
        static let korean = Words(tabs: ["배우기", "플레이", "설정"],
                                  settings: "언어와 화면",
                                  learn: "선택 공부")
    }

    /// The whole app follows the switch at once: the tab bar, the Settings screen and
    /// a screen on another tab, with no relaunch.
    private func switchLanguage(toEnglish: Bool, in app: XCUIApplication,
                                file: StaticString = #filePath, line: UInt = #line) {
        let now = toEnglish ? Words.english : Words.korean
        let old = toEnglish ? Words.korean : Words.english
        let name = toEnglish ? "en" : "ko"
        let picker = app.buttons["settings-language"]
        for _ in 0..<12 where !picker.isHittable { app.swipeUp() }
        XCTAssertTrue(picker.isHittable, file: file, line: line)
        picker.tap()
        app.buttons[toEnglish ? "language-english" : "language-korean"].tap()
        // Look first, then assert, so a stale screen is still captured.
        let settingsSwitched = app.staticTexts[now.settings].waitForExistence(timeout: 5)
        capture("settings-after-switch-to-\(name)", app)
        let tabs = app.tabBars.buttons
        tabs.element(boundBy: 0).tap()
        let elective = app.buttons["learn-study"]
        let learnSwitched = elective.waitForExistence(timeout: 5) && elective.label == now.learn
        capture("learn-after-switch-to-\(name)", app)
        XCTAssertTrue(settingsSwitched, "Settings did not switch to \(name)", file: file, line: line)
        XCTAssertTrue(learnSwitched, "Learn did not switch to \(name)", file: file, line: line)
        XCTAssertNotEqual(elective.label, old.learn, file: file, line: line)
        for (label, stale) in zip(now.tabs, old.tabs) {
            XCTAssertTrue(tabs[label].exists, "Tab \(label) missing after switching to \(name)",
                          file: file, line: line)
            XCTAssertFalse(tabs[stale].exists, file: file, line: line)
        }
        tabs.element(boundBy: 2).tap()
        XCTAssertTrue(app.staticTexts[now.settings].waitForExistence(timeout: 5), file: file, line: line)
        XCTAssertFalse(app.staticTexts[old.settings].exists, file: file, line: line)
    }
}
