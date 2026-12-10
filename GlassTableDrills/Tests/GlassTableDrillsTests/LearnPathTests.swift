// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import Foundation
import XCTest
@testable import GlassTableDrills

final class LearnPathTests: XCTestCase {
    func testPathFollowsTheRecommendedUnitOrder() {
        XCTAssertEqual(LearnPathUnit.path.map(\.id), [
            "unitA", "unitB", "turns", "chips", "allIns", "startingHands", "possibleHands", "winningCards",
            "priceChance", "tableContexts", "capstone", "independentHands", "readHands", "decideHands",
        ])
        XCTAssertFalse(LearnPathUnit.path.contains(.table(.milestone)), "The practice hand stays optional")
        XCTAssertTrue(TableCourseUnit.electives.allSatisfy { !LearnPathUnit.path.contains(.table($0)) })
        XCTAssertEqual(LearnPath(state: ProgressState()).lessonCount,
                       LearnPathUnit.path.reduce(0) { $0 + $1.lessons.count })
    }

    func testFreshLearnerOpensOnTheFirstLessonAndEverythingElseIsLocked() {
        let path = LearnPath(state: ProgressState())
        XCTAssertEqual(path.currentUnitIndex, 0)
        XCTAssertEqual(path.currentLessonIndex, 0)
        XCTAssertEqual(path.deckStartIndex, 0)
        XCTAssertFalse(path.isComplete)
        let first = path.currentUnit.cards[0]
        XCTAssertEqual(first.lesson, .unitA(.privateCards))
        XCTAssertEqual(first.status, .current)
        XCTAssertEqual(first.destination, .unit(.unitA))
        XCTAssertFalse(first.resumes)
        let rest = path.units.flatMap(\.cards).dropFirst()
        XCTAssertTrue(rest.allSatisfy { $0.status == .locked && $0.destination == nil })
        XCTAssertEqual(path.doneLessonCount, 0)
        XCTAssertTrue(path.units.dropFirst().allSatisfy(\.isLocked))
    }

    func testMidUnitLearnerOpensOnTheSavedLessonWithEarlierLessonsDone() throws {
        var state = ProgressState()
        state.unitA = try unitA(at: .findPair)
        let path = LearnPath(state: state)
        XCTAssertEqual(path.currentUnitIndex, 0)
        XCTAssertEqual(path.currentLessonIndex, 2)
        XCTAssertEqual(path.deckStartIndex, 2)
        XCTAssertEqual(path.currentUnit.cards.map(\.status), [.done, .done, .current, .locked, .locked])
        XCTAssertEqual(path.currentUnit.doneCount, 2)
        XCTAssertEqual(path.currentUnit.cards.map(\.number), [1, 2, 3, 4, 5])
        // A finished lesson replays as that lesson's review; the current one resumes the unit.
        XCTAssertEqual(path.currentUnit.cards[0].destination, .review(.lesson(.privateCards)))
        XCTAssertEqual(path.currentUnit.cards[1].destination, .review(.lesson(.rankAndSuit)))
        XCTAssertEqual(path.currentUnit.cards[2].destination, .unit(.unitA))
        XCTAssertNil(path.currentUnit.cards[3].destination)
    }

    func testStartedLessonResumesAndUnstartedOneStarts() throws {
        var progress = try unitA(at: .findPair)
        var state = ProgressState()
        state.unitA = progress
        XCTAssertFalse(LearnPath(state: state).currentUnit.cards[2].resumes)
        XCTAssertTrue(progress.apply(.advance), "Move past the first example")
        state.unitA = progress
        XCTAssertTrue(LearnPath(state: state).currentUnit.cards[2].resumes)
    }

    func testResultsNotYetAcknowledgedKeepTheLessonCurrent() throws {
        var progress = try unitA(at: .rankAndSuit)
        while progress.phase == .lesson || progress.phase == .retry { try step(&progress) }
        XCTAssertEqual(progress.phase, .results)
        var state = ProgressState()
        state.unitA = progress
        let path = LearnPath(state: state)
        XCTAssertEqual(path.currentLessonIndex, 1)
        XCTAssertEqual(path.currentUnit.cards[1].status, .current)
        XCTAssertTrue(path.currentUnit.cards[1].resumes)
    }

    func testFinishedUnitMovesTheDeckToTheNextUnit() throws {
        var state = ProgressState()
        state.unitA = try unitA(at: nil)
        let path = LearnPath(state: state)
        XCTAssertEqual(path.currentUnitIndex, 1)
        XCTAssertEqual(path.currentUnit.unit, .unitB)
        XCTAssertEqual(path.currentLessonIndex, 0)
        XCTAssertEqual(path.currentUnit.cards[0].status, .current)
        XCTAssertEqual(path.currentUnit.cards[0].destination, .unit(.unitB))
        XCTAssertEqual(path.units[0].doneCount, 5)
        XCTAssertEqual(path.doneUnitCount, 1)
        XCTAssertTrue(path.units[0].cards.allSatisfy { $0.status == .done && $0.opens })
    }

    func testLessonsAheadOfTheCurrentOneNeverOpen() throws {
        var state = ProgressState()
        state.unitA = try unitA(at: .streets)
        let path = LearnPath(state: state)
        for card in path.units.flatMap(\.cards) where card.status == .locked {
            XCTAssertNil(card.destination, card.id)
            XCTAssertFalse(card.resumes, card.id)
        }
        XCTAssertEqual(path.units.flatMap(\.cards).filter { $0.status == .current }.map(\.id), ["a4"])
    }

    /// Older builds let a learner open any unit. That saved lesson stays resumable, and the
    /// path's recommendation does not move past the unfinished earlier unit.
    func testUnitStartedOutOfOrderStaysResumableButNotCurrent() throws {
        var state = ProgressState()
        var turns = TableCourseProgress(unit: .turns)
        try finishLesson(&turns)
        state.tableCourse = [TableCourseUnit.turns.rawValue: turns]
        let path = LearnPath(state: state)
        XCTAssertEqual(path.currentUnit.unit, .unitA)
        let row = try XCTUnwrap(path.units.first { $0.unit == .table(.turns) })
        XCTAssertEqual(row.cards[0].status, .done)
        XCTAssertEqual(row.cards[1].status, .started)
        XCTAssertEqual(row.cards[1].destination, .unit(.table(.turns)))
        XCTAssertEqual(row.cards[2].status, .locked)
        XCTAssertEqual(path.units.flatMap(\.cards).filter { $0.status == .current }.count, 1)
    }

    func testCompletedPathOpensOnTheLastLessonWithNothingCurrent() throws {
        var state = ProgressState()
        state.unitA = try unitA(at: nil)
        state.unitB = try unitB()
        var table: [String: TableCourseProgress] = [:]
        for unit in TableCourseUnit.corePath + TableCourseUnit.completionPractice {
            var progress = TableCourseProgress(unit: unit)
            while progress.phase != .finished { try finishLesson(&progress) }
            table[unit.rawValue] = progress
        }
        state.tableCourse = table
        let path = LearnPath(state: state)
        XCTAssertTrue(path.isComplete)
        XCTAssertNil(path.currentLessonIndex)
        XCTAssertEqual(path.currentUnit.unit, .table(.decideHands))
        XCTAssertEqual(path.deckStartIndex, path.currentUnit.cards.count - 1)
        XCTAssertEqual(path.doneLessonCount, path.lessonCount)
        XCTAssertEqual(path.doneUnitCount, LearnPathUnit.path.count)
        XCTAssertTrue(path.units.flatMap(\.cards).allSatisfy(\.opens), "Every finished lesson replays")
    }

    func testOutOfOrderAllInsKeepsThePriorResultAndDoesNotUnlockChips() throws {
        var state = ProgressState()
        var allIns = TableCourseProgress(unit: .allIns)
        try finishLesson(&allIns)
        state.tableCourse = [TableCourseUnit.allIns.rawValue: allIns]
        let path = LearnPath(state: state)
        let row = try XCTUnwrap(path.units.first { $0.unit == .table(.allIns) })
        let result = try XCTUnwrap(allIns.completedResults.first)
        XCTAssertEqual(row.cards[0].destination, .lessonResult(LearnLessonScore(result)))
        XCTAssertEqual(row.cards[1].status, .started)
        XCTAssertTrue(path.allowsOpening(.allIns))
        XCTAssertFalse(path.allowsOpening(.chips))
    }

    func testFinishedLessonWithoutItsOwnReviewFallsBackToTheUnit() throws {
        var state = ProgressState()
        state.unitA = try unitA(at: nil)
        state.unitB = try unitB()
        let path = LearnPath(state: state)
        let checkpoint = try XCTUnwrap(path.units[1].cards.last)
        XCTAssertEqual(checkpoint.lesson, .unitB(.checkpoint))
        XCTAssertEqual(checkpoint.destination, .review(.unitB))

        // Spaced-review units have no lesson-bank review. Each card opens its own saved result.
        var allIns = TableCourseProgress(unit: .allIns)
        while allIns.phase != .finished { try finishLesson(&allIns) }
        state.tableCourse = [TableCourseUnit.allIns.rawValue: allIns]
        let row = try XCTUnwrap(LearnPath(state: state).units.first { $0.unit == .table(.allIns) })
        XCTAssertEqual(row.cards.map(\.destination), allIns.completedResults.map { .lessonResult(LearnLessonScore($0)) })
    }

    func testFirstFinalAssessmentAnswerMarksTheCardAsResumable() throws {
        var state = ProgressState()
        var unit = TableCourseProgress(unit: .decideHands)
        while unit.lesson != .s11 { try finishLesson(&unit) }
        XCTAssertTrue(unit.apply(.select(0)))
        state.tableCourse = [TableCourseUnit.decideHands.rawValue: unit]

        let path = LearnPath(state: state)
        let row = try XCTUnwrap(path.units.first { $0.unit == .table(.decideHands) })
        let card = try XCTUnwrap(row.cards.first { $0.lesson == .table(.s11) })
        XCTAssertTrue(card.resumes)
    }

    func testCapstoneShowdownReplaysTheUnitInsteadOfAnEarlierSharedSkill() throws {
        var state = ProgressState()
        state.unitB = try unitB()
        var capstone = TableCourseProgress(unit: .capstone)
        while capstone.phase != .finished { try finishLesson(&capstone) }
        state.tableCourse = [TableCourseUnit.capstone.rawValue: capstone]

        let path = LearnPath(state: state)
        let unit = try XCTUnwrap(path.units.first { $0.unit == .table(.capstone) })
        let card = try XCTUnwrap(unit.cards.first { $0.lesson == .table(.i5) })
        XCTAssertEqual(card.destination, .review(.tableUnit(.capstone)))

        let scope = CourseReviewScope.unitB
        let eligible = CourseReviewSession.eligibleSkills(in: state, scope: scope)
        state.courseReview = try XCTUnwrap(CourseReviewSession(scope: scope, eligibleSkills: eligible, seed: 2))
        let busyPath = LearnPath(state: state)
        let savedUnit = try XCTUnwrap(busyPath.units.first { $0.unit == .table(.capstone) })
        let busyCard = try XCTUnwrap(savedUnit.cards.first { $0.lesson == .table(.i5) })
        let result = try XCTUnwrap(capstone.completedResults.first { $0.lesson == .i5 })
        XCTAssertEqual(busyCard.destination, .lessonResult(LearnLessonScore(result)))
    }

    func testBusyReviewLeavesSavedUnitAAndUnitBLessonScoresReachable() throws {
        var state = ProgressState()
        state.unitA = try unitA(at: .rankAndSuit)
        state.unitB = try unitB()
        let scope = CourseReviewScope.unitB
        let eligible = CourseReviewSession.eligibleSkills(in: state, scope: scope)
        state.courseReview = try XCTUnwrap(CourseReviewSession(scope: scope, eligibleSkills: eligible, seed: 3))

        let resultA = try XCTUnwrap(state.unitA?.completedResults.first)
        let busy = LearnPath(state: state)
        XCTAssertEqual(busy.units[0].cards[0].destination, .lessonResult(LearnLessonScore(resultA)))

        let otherScope = CourseReviewScope.lesson(.privateCards)
        let studied = CourseReviewSession.eligibleSkills(in: state, scope: otherScope)
        state.courseReview = try XCTUnwrap(CourseReviewSession(scope: otherScope, eligibleSkills: studied, seed: 3))
        let resultB = try XCTUnwrap(state.unitB?.completedResults.first)
        XCTAssertEqual(LearnPath(state: state).units[1].cards[0].destination, .lessonResult(LearnLessonScore(resultB)))
    }

    func testFinishedReviewRemainsAvailableWithoutReplacingTheSavedLessonScore() throws {
        var state = ProgressState()
        state.unitA = try unitA(at: .findPair)
        let scope = CourseReviewScope.lesson(.rankAndSuit)
        let skills = CourseReviewSession.eligibleSkills(in: state, scope: scope)
        var review = try XCTUnwrap(CourseReviewSession(scope: scope, eligibleSkills: skills, seed: 3))
        state.courseReview = review
        XCTAssertEqual(LearnPath(state: state).units[0].cards[1].destination, .review(scope))

        while review.phase == .question {
            let activity = try XCTUnwrap(review.activity)
            XCTAssertTrue(review.apply(.select(try XCTUnwrap(activity.correctChoice))))
            XCTAssertTrue(review.apply(.submit))
            XCTAssertTrue(review.apply(.advance))
        }
        XCTAssertEqual(review.phase, .setResults)
        XCTAssertTrue(review.apply(.advance))
        XCTAssertEqual(review.phase, .finished)

        state.courseReview = review
        let result = try XCTUnwrap(state.unitA?.completedResults.first { $0.lesson == .rankAndSuit })
        XCTAssertEqual(LearnPath(state: state).units[0].cards[1].destination, .lessonResult(LearnLessonScore(result)))
        XCTAssertEqual(state.courseReview, review)
    }

    func testPairResultUsesTheBestSavedReplayWithoutChangingTheUnitSnapshot() throws {
        var state = ProgressState()
        state.unitA = try unitA(at: nil)
        state.unitB = try unitB(pairBest: 6)
        let scope = CourseReviewScope.lesson(.privateCards)
        let skills = CourseReviewSession.eligibleSkills(in: state, scope: scope)
        state.courseReview = try XCTUnwrap(CourseReviewSession(scope: scope, eligibleSkills: skills, seed: 3))

        let saved = try XCTUnwrap(state.unitB?.completedResults.first { $0.lesson == .pairComparison })
        let before = LearnPath(state: state).units[1].cards[1]
        XCTAssertEqual(before.destination, .lessonResult(LearnLessonScore(saved)))
        XCTAssertEqual(saved.firstRight, 6)

        var pair = PairLessonProgress(seed: 42)
        XCTAssertTrue(pair.apply(.advance))
        while let question = pair.currentQuestion {
            XCTAssertTrue(pair.apply(.select(question.winner)))
            XCTAssertTrue(pair.apply(.submit))
            XCTAssertTrue(pair.apply(.advance))
        }
        XCTAssertEqual(pair.bestFirstRight, 8)
        state.pairLesson = pair
        let card = LearnPath(state: state).units[1].cards[1]
        XCTAssertEqual(card.destination, .lessonResult(LearnLessonScore(saved.withLatestPairBest(pair))))
        XCTAssertEqual(saved.withLatestPairBest(pair).firstRight, 8)
        XCTAssertEqual(state.unitB?.completedResults.first { $0.lesson == .pairComparison }, saved)
    }

    func testOnlyTheRealCheckpointsAreMarkedAsUnitChecks() {
        let checks = LearnPathUnit.path.flatMap(\.lessons).filter(\.isUnitCheck).map(\.id)
        XCTAssertEqual(checks, ["b13", "c9", "d6"])
        for unit in LearnPathUnit.path {
            for lesson in unit.lessons.dropLast() { XCTAssertFalse(lesson.isUnitCheck, lesson.id) }
        }
    }

    func testQuestionCountsMatchWhatTheLessonGrades() throws {
        XCTAssertEqual(LearnPathLesson.unitA(.privateCards).questionCount, UnitAProgress().questionCount)
        XCTAssertEqual(LearnPathLesson.unitB(.pairBeatsHighCard).questionCount, UnitBProgress().questionCount)
        XCTAssertEqual(LearnPathLesson.unitB(.pairComparison).questionCount, 10)
        for unit in TableCourseUnit.corePath + TableCourseUnit.completionPractice {
            var progress = TableCourseProgress(unit: unit)
            for lesson in unit.lessons {
                XCTAssertEqual(LearnPathLesson.table(lesson).questionCount, progress.questionCount, lesson.id)
                XCTAssertGreaterThan(progress.questionCount, 0, lesson.id)
                if lesson != unit.lessons.last { try finishLesson(&progress) }
            }
        }
    }

    /// Reading the path never changes saved progress, so resume works exactly as before.
    func testReadingThePathLeavesSavedProgressUnchanged() throws {
        var state = ProgressState()
        var progress = try unitA(at: .findPair)
        XCTAssertTrue(progress.apply(.advance))
        state.unitA = progress
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let before = try encoder.encode(state)
        _ = LearnPath(state: state)
        XCTAssertEqual(try encoder.encode(state), before)
        XCTAssertEqual(state.unitA, progress)
    }

    // MARK: Helpers

    /// Unit A stopped at the start of `lesson`, or finished when `nil`.
    private func unitA(at lesson: UnitALesson?) throws -> UnitAProgress {
        var progress = UnitAProgress()
        while progress.phase != .finished && progress.lesson != lesson || progress.phase == .results {
            try step(&progress)
        }
        return progress
    }

    private func step(_ progress: inout UnitAProgress) throws {
        let action: UnitAAction
        if let activity = progress.activity, activity.kind != .example, !progress.revealed {
            action = progress.selection == nil ? .select(activity.rightIndex ?? 0) : .submit
        } else {
            action = .advance
        }
        XCTAssertTrue(progress.apply(action))
    }

    private func unitB(pairBest: Int = 8) throws -> UnitBProgress {
        var progress = UnitBProgress()
        while progress.phase != .finished {
            let action: UnitBAction
            if progress.phase == .pairLesson {
                action = .completePairLesson(bestFirstRight: pairBest)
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

    /// Answers the current lesson and moves on to the next one, or finishes the unit.
    private func finishLesson(_ progress: inout TableCourseProgress) throws {
        let lesson = progress.lesson
        while progress.lesson == lesson && progress.phase != .finished {
            let action: TableCourseAction
            if let activity = progress.activity, !activity.isExample, !progress.revealed {
                action = progress.selection == nil ? .select(try XCTUnwrap(activity.correctChoice)) : .submit
            } else {
                action = .advance
            }
            XCTAssertTrue(progress.apply(action))
        }
    }

    func testEveryPathLessonHasAnOutcomeInBothLanguages() {
        for unit in LearnPathUnit.path {
            for lesson in unit.lessons {
                for language in [LearningLanguage.korean, .english] {
                    XCTAssertFalse(lesson.outcome(in: language).isEmpty, "\(lesson.id) \(language)")
                }
                XCTAssertGreaterThanOrEqual(lesson.estimatedMinutes, 1)
            }
        }
        XCTAssertEqual(LearnLessonOutcomes.table.count, LearnPathUnit.path.reduce(0) { $0 + $1.lessons.count })
    }
}
