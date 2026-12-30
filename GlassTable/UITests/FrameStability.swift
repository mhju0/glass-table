// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import XCTest

/// The smallest side a control may have: 44 points. A frame comes back as the difference of two
/// screen positions, so an exact 44 can read 43.999….
let smallestTapTarget: CGFloat = 43.99

extension XCUIElement {
    /// Waits until the frame reads the same on two polls in a row, so a measurement or
    /// tap never lands while a scroll is still decelerating.
    func waitForStableFrame(timeout: TimeInterval = 3) {
        var last = frame
        var stableReads = 0
        let deadline = Date().addingTimeInterval(timeout)
        while stableReads < 2, Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.15))
            let now = frame
            let same = abs(now.minX - last.minX) < 0.5 && abs(now.minY - last.minY) < 0.5
                && abs(now.width - last.width) < 0.5 && abs(now.height - last.height) < 0.5
            stableReads = same ? stableReads + 1 : 0
            last = now
        }
    }
}

extension XCUIApplication {
    /// Leaves the app with the Home button, stays away for `pause` seconds and opens it again.
    ///
    /// Each step waits for the one before it. On a busy runner the simulator acted on the button
    /// ten seconds late: the app was opened again first, then left the screen and took the next
    /// tap with it (run 52743029990).
    func leaveAndReturn(after pause: TimeInterval, file: StaticString = #filePath, line: UInt = #line) {
        XCUIDevice.shared.press(.home)
        let left = XCTNSPredicateExpectation(predicate: NSPredicate { [weak self] _, _ in
            self?.state != .runningForeground
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [left], timeout: 30), .completed,
                       "The app has left the screen", file: file, line: line)
        RunLoop.current.run(until: Date().addingTimeInterval(pause))
        activate()
        XCTAssertTrue(wait(for: .runningForeground, timeout: 30), "The app is back", file: file, line: line)
    }
}

extension XCUIApplication {
    /// Moves `page` until the middle of `control` is clear of the page's header (`top`), of the panel
    /// at its bottom (`bottom`) and of the home indicator.
    ///
    /// `isHittable` is true as soon as an edge of a control shows, but `tap()` presses the middle.
    /// On iOS 17 six taps landed under a header, on the rim of a panel or on the last points of the
    /// screen that way, and nothing happened.
    func bringIntoReach(_ control: XCUIElement, on page: XCUIElement? = nil, below top: CGFloat? = nil,
                        above bottom: CGFloat? = nil, file: StaticString = #filePath, line: UInt = #line) {
        let scroll = page ?? (self as XCUIElement)
        let view = scroll.frame
        let top = max(view.minY, top ?? view.minY)
        let bottom = min(view.maxY, bottom ?? view.maxY, frame.maxY - 34)
        let room = bottom - top
        var last: CGFloat?
        for _ in 0..<30 {
            guard control.exists else { scroll.swipeUp(); continue }
            control.waitForStableFrame()
            let middle = control.frame.midY
            if control.isHittable, middle > top + 4, middle < bottom - 4 { return }
            // The page has reached its end, or the control stands in a fixed panel.
            if let last, abs(middle - last) < 1 { break }
            last = middle
            let way = top + room / 2 - middle
            if abs(way) > view.height {
                if way < 0 { scroll.swipeUp() } else { scroll.swipeDown() }
            } else {
                // From the middle of the page, where no header or panel can take the drag.
                coordinate(withNormalizedOffset: .zero)
                    .withOffset(CGVector(dx: view.midX, dy: top + room / 2))
                    .slowDrag(by: CGVector(dx: 0, dy: max(-room * 0.45, min(room * 0.45, way))))
            }
        }
        XCTAssertTrue(control.isHittable, "\(control) is out of reach", file: file, line: line)
    }
}

extension XCUICoordinate {
    /// A press-drag-hold that moves content by `offset` without a fling, so the travel is
    /// the drag distance rather than whatever momentum the runner's timing produces.
    func slowDrag(by offset: CGVector) {
        press(forDuration: 0.1, thenDragTo: withOffset(offset), withVelocity: .slow, thenHoldForDuration: 0.3)
    }
}

/// Closes the table's game menu by pressing the table below it. Returns the pressed point, or
/// nil without pressing when the menu leaves no clear spot there.
///
/// The point stays away from the screen edges: on a busy runner a tap two points from the left
/// edge reached the app and the menu stayed open (run 52394922203).
@discardableResult
func pressBelowGameMenu(in app: XCUIApplication) -> CGPoint? {
    let viewport = app.frame
    let quest = app.buttons["free-menu-quest"]
    // At the largest text the menu scrolls, and its last action lies far below the part that
    // shows. So measure the menu's own surface, not its actions.
    let ancestors = app.otherElements.containing(.button, identifier: "free-menu-quest")
    guard let surface = ancestors.allElementsBoundByIndex.first(where: {
        $0.frame.width < viewport.width && $0.frame.contains(quest.frame)
    }) else { return nil }
    surface.waitForStableFrame()
    let bounds = surface.frame
    // 34 points at the bottom belong to the home indicator.
    let point = CGPoint(x: viewport.midX, y: (bounds.maxY + viewport.maxY - 34) / 2)
    guard viewport.contains(point), !bounds.contains(point),
          !app.buttons["free-game-menu"].frame.contains(point) else { return nil }
    app.coordinate(withNormalizedOffset: .zero)
        .withOffset(CGVector(dx: point.x - viewport.minX, dy: point.y - viewport.minY))
        .press(forDuration: 0.2)
    return point
}

/// Returns the recap's detail button with a full tap target above the pinned controls.
func revealHandReviewDetails(in app: XCUIApplication) -> XCUIElement {
    let body = app.scrollViews["free-review-content"]
    let detail = app.buttons["free-review-decisions"]
    XCTAssertTrue(body.waitForExistence(timeout: 10))
    XCTAssertTrue(detail.waitForExistence(timeout: 5))
    let next = app.buttons["free-review-next-hand"]
    let footer = next.exists ? next : app.buttons["free-progress-close"]
    XCTAssertTrue(footer.waitForExistence(timeout: 5))
    footer.waitForStableFrame()
    let viewport = body.frame
    let top = max(130, viewport.minY)
    let bottom = min(footer.frame.minY - 8, viewport.maxY)
    for _ in 0..<12 {
        detail.waitForStableFrame()
        let frame = detail.frame
        if detail.isHittable, frame.minY >= top - 0.5, frame.maxY <= bottom + 0.5 { return detail }
        // Start on noninteractive content, clear of the detail button and pinned controls.
        let below = frame.maxY > bottom
        let startY = below ? min(frame.minY - 32, bottom - 48) : max(frame.maxY + 32, top + 48)
        let endY = below ? max(top + 16, startY - 160) : min(bottom - 16, startY + 160)
        let start = app.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: viewport.midX, dy: startY))
        start.slowDrag(by: CGVector(dx: 0, dy: endY - startY))
    }
    XCTFail("View all decisions is outside the recap viewport: \(detail.frame), \(top)...\(bottom)")
    return detail
}
