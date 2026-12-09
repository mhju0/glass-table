// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import XCTest
import GlassTableDrills
@testable import GlassTable

final class FeltAnnouncementsTests: XCTestCase {
    private var defaults: UserDefaults!
    private let suite = "FeltAnnouncementsTests"

    override func setUp() {
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
    }

    override func tearDown() { defaults.removePersistentDomain(forName: suite) }

    private func strong(_ count: Int) -> ProgressState {
        var state = ProgressState()
        for skill in Curriculum.skills.prefix(count) { state.concepts[skill.rawValue] = ConceptRecord(tier: .proficient) }
        return state
    }

    func testBaselineHidesFeltsAlreadyOpenAtFirstLaunch() {
        let state = strong(10)
        FeltAnnouncements.recordBaseline(in: state, defaults: defaults)
        XCTAssertTrue(FeltAnnouncements.newlyOpened(in: state, defaults: defaults).isEmpty)
    }

    func testANewUnlockIsToldOnceAndThenNever() {
        FeltAnnouncements.recordBaseline(in: ProgressState(), defaults: defaults)
        let state = strong(5)
        XCTAssertEqual(FeltAnnouncements.newlyOpened(in: state, defaults: defaults), [.slate])
        FeltAnnouncements.markTold(in: state, defaults: defaults)
        XCTAssertTrue(FeltAnnouncements.newlyOpened(in: state, defaults: defaults).isEmpty)
    }

    func testBaselineDoesNotOverwriteAnExistingRecord() {
        FeltAnnouncements.recordBaseline(in: ProgressState(), defaults: defaults)
        FeltAnnouncements.recordBaseline(in: strong(10), defaults: defaults)
        XCTAssertEqual(Set(FeltAnnouncements.newlyOpened(in: strong(10), defaults: defaults)), [.slate, .oxblood])
    }
}
