// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import XCTest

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

extension XCUICoordinate {
    /// A press-drag-hold that moves content by `offset` without a fling, so the travel is
    /// the drag distance rather than whatever momentum the runner's timing produces.
    func slowDrag(by offset: CGVector) {
        press(forDuration: 0.1, thenDragTo: withOffset(offset), withVelocity: .slow, thenHoldForDuration: 0.3)
    }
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
        if detail.isHittable, frame.midY - 22 >= top, frame.midY + 22 <= bottom { return detail }
        // Start on noninteractive content, clear of the detail button and pinned controls.
        let below = frame.midY + 22 > bottom
        let startY = below ? min(frame.minY - 32, bottom - 48) : max(frame.maxY + 32, top + 48)
        let endY = below ? max(top + 16, startY - 160) : min(bottom - 16, startY + 160)
        let start = app.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: viewport.midX, dy: startY))
        start.slowDrag(by: CGVector(dx: 0, dy: endY - startY))
    }
    XCTFail("View all decisions is outside the recap viewport: \(detail.frame), \(top)...\(bottom)")
    return detail
}
