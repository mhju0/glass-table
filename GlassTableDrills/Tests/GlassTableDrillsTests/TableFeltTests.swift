// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import Foundation
import XCTest
@testable import GlassTableDrills

final class TableFeltTests: XCTestCase {
    func testFreshStateOpensOnlyTheDefaultFelt() {
        XCTAssertEqual(TableFelt.unlocked(in: ProgressState()), [.green])
    }

    func testMidnightOpensWhenUnitOneIsFinished() throws {
        var state = ProgressState()
        state.unitA = try finishedUnitA()
        XCTAssertEqual(TableFelt.unlocked(in: state), [.green, .midnight])
        var partial = ProgressState()
        partial.unitA = UnitAProgress()
        XCTAssertFalse(TableFelt.midnight.isUnlocked(in: partial))
    }

    func testSlateAndOxbloodFollowTheNumberOfStrongSkills() {
        var state = ProgressState()
        setStrong(&state, count: 4)
        XCTAssertFalse(TableFelt.slate.isUnlocked(in: state))
        setStrong(&state, count: 5)
        XCTAssertTrue(TableFelt.slate.isUnlocked(in: state))
        XCTAssertFalse(TableFelt.oxblood.isUnlocked(in: state))
        setStrong(&state, count: 9)
        XCTAssertFalse(TableFelt.oxblood.isUnlocked(in: state))
        setStrong(&state, count: 10)
        XCTAssertTrue(TableFelt.oxblood.isUnlocked(in: state))
        XCTAssertFalse(TableFelt.plum.isUnlocked(in: state))
    }

    func testMasteredSkillsCountAsStrongOrBetter() {
        var state = ProgressState()
        for skill in Curriculum.skills.prefix(5) { state.concepts[skill.rawValue] = ConceptRecord(tier: .mastered) }
        XCTAssertTrue(TableFelt.slate.isUnlocked(in: state))
    }

    func testFamiliarSkillsDoNotCount() {
        var state = ProgressState()
        for skill in Curriculum.skills { state.concepts[skill.rawValue] = ConceptRecord(tier: .familiar) }
        XCTAssertEqual(TableFelt.unlocked(in: state), [.green])
    }

    func testPlumNeedsTheWholeCoreCourse() throws {
        var state = try finishedCore(skipping: nil)
        XCTAssertTrue(TableFelt.plum.isUnlocked(in: state))
        XCTAssertEqual(TableFelt.unlocked(in: state), [.green, .midnight, .plum])
        state = try finishedCore(skipping: .capstone)
        XCTAssertFalse(TableFelt.plum.isUnlocked(in: state))
    }

    func testAChoiceThatIsLockedFallsBackToTheDefault() throws {
        XCTAssertEqual(TableFelt.resolved("plum", in: ProgressState()), .green)
        XCTAssertEqual(TableFelt.resolved("nonsense", in: ProgressState()), .green)
        XCTAssertEqual(TableFelt.resolved(nil, in: ProgressState()), .green)
        var state = ProgressState()
        state.unitA = try finishedUnitA()
        XCTAssertEqual(TableFelt.resolved("midnight", in: state), .midnight)
        // A reset takes the unit away; the stored choice stays but no longer applies.
        XCTAssertEqual(TableFelt.resolved("midnight", in: ProgressState()), .green)
    }

    func testEveryFeltNamesItsConditionInBothLanguages() {
        for felt in TableFelt.allCases {
            for language in [LearningLanguage.korean, .english] {
                XCTAssertFalse(felt.title(in: language).isEmpty)
                XCTAssertFalse(felt.requirement(in: language).isEmpty)
            }
        }
        XCTAssertEqual(TableFelt.midnight.requirement(in: .korean), "1단원을 마치면 열려요")
    }

    /// Table text and the accent must stay readable on every felt: at least 4.5:1 on the
    /// darkest and the lightest shade drawn under text.
    func testTableTextKeepsFourPointFiveContrastOnEveryFelt() {
        let text: UInt32 = 0xFFF7E5, accent: UInt32 = 0xFFEDBA
        for felt in TableFelt.allCases {
            let shades = felt.shades
            for under in [shades.deep, shades.felt, shades.light] {
                XCTAssertGreaterThanOrEqual(ColorContrast.ratio(text, under), 4.5, "\(felt) text on \(String(under, radix: 16))")
                XCTAssertGreaterThanOrEqual(ColorContrast.ratio(accent, under), 4.5, "\(felt) accent on \(String(under, radix: 16))")
            }
        }
    }

    func testSeatLineOnTheDefaultFeltStaysWithinAStepOfTheOriginalTable() {
        let line = TableFelt.green.shades.seatLine
        for shift in [UInt32(16), 8, 0] {
            let got = Int((line >> shift) & 0xFF), original = Int((0x487A64 >> shift) & 0xFF)
            XCTAssertLessThanOrEqual(abs(got - original), 2)
        }
    }

    func testContrastMatchesKnownValues() {
        XCTAssertEqual(ColorContrast.ratio(0xFFFFFF, 0x000000), 21, accuracy: 0.001)
        XCTAssertEqual(ColorContrast.ratio(0x777777, 0x777777), 1, accuracy: 0.001)
    }

    // MARK: Fixtures

    private func setStrong(_ state: inout ProgressState, count: Int) {
        state.concepts = [:]
        for skill in Curriculum.skills.prefix(count) { state.concepts[skill.rawValue] = ConceptRecord(tier: .proficient) }
    }

    private func finishedUnitA() throws -> UnitAProgress {
        var progress = UnitAProgress()
        while progress.phase != .finished {
            let action: UnitAAction
            if let activity = progress.activity, activity.kind != .example, !progress.revealed {
                action = progress.selection == nil ? .select(activity.rightIndex ?? 0) : .submit
            } else {
                action = .advance
            }
            XCTAssertTrue(progress.apply(action))
        }
        return progress
    }

    private func finishedUnitB() throws -> UnitBProgress {
        var progress = UnitBProgress()
        while progress.phase != .finished {
            let action: UnitBAction
            if progress.phase == .pairLesson {
                action = .completePairLesson(bestFirstRight: 8)
            } else if let activity = progress.activity, !progress.revealed {
                switch activity.kind {
                case .example:
                    action = .advance
                case .choice:
                    action = progress.selection == nil ? .select(try XCTUnwrap(activity.correctChoice)) : .submit
                case .bestFive:
                    for (index, card) in (activity.learner + activity.board).enumerated()
                        where activity.correctFive.contains(card) {
                        XCTAssertTrue(progress.apply(.toggleCard(index)))
                    }
                    action = .submit
                }
            } else {
                action = .advance
            }
            XCTAssertTrue(progress.apply(action))
        }
        return progress
    }

    private func finishedCore(skipping skipped: TableCourseUnit?) throws -> ProgressState {
        var state = ProgressState()
        state.unitA = try finishedUnitA()
        state.unitB = try finishedUnitB()
        var table: [String: TableCourseProgress] = [:]
        for unit in TableCourseUnit.corePath where unit != skipped {
            var progress = TableCourseProgress(unit: unit)
            while progress.phase != .finished {
                let action: TableCourseAction
                if let activity = progress.activity, !activity.isExample, !progress.revealed {
                    action = progress.selection == nil ? .select(try XCTUnwrap(activity.correctChoice)) : .submit
                } else {
                    action = .advance
                }
                XCTAssertTrue(progress.apply(action))
            }
            table[unit.rawValue] = progress
        }
        state.tableCourse = table
        return state
    }
}
