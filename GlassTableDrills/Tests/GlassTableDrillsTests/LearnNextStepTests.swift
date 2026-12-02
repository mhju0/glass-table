// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import Foundation
import XCTest
@testable import GlassTableDrills

final class LearnNextStepTests: XCTestCase {
    private let today = DayKey(raw: "2026-12-02")!
    private let tomorrow = DayKey(raw: "2026-12-03")!

    private func step(_ state: ProgressState, legacyDue: Int = 0, on day: DayKey? = nil) -> LearnNextStep {
        LearnNextStep(state: state, courseDay: day ?? today, pairDay: day ?? today, legacyDue: legacyDue)
    }

    func testANewLearnerIsSentToTheLessonAndOpenEndedReviewsNeverBlockIt() {
        let state = ProgressState()
        XCTAssertEqual(step(state).primary, .lesson)
        let withOld = step(state, legacyDue: 3)
        XCTAssertEqual(withOld.primary, .lesson, "an older skill review recurs, so it stays secondary")
        XCTAssertEqual(withOld.secondary, [.skillReview(count: 3)])
    }

    func testAnUnfinishedReviewWinsAndItsResultsAreSecondaryOnceFinished() throws {
        var state = ProgressState()
        var review = try XCTUnwrap(CourseReviewSession(scope: .unitA, eligibleSkills: [.privateCards], seed: 4))
        state.courseReview = review
        XCTAssertEqual(step(state).primary, .resumeCourseReview(.unitA))
        while review.phase != .finished {
            if !review.revealed, let activity = review.activity, review.phase != .setResults {
                XCTAssertTrue(review.apply(.select(try XCTUnwrap(activity.correctChoice))))
                XCTAssertTrue(review.apply(.submit))
            }
            XCTAssertTrue(review.apply(.advance))
        }
        state.courseReview = review
        let finished = step(state)
        XCTAssertEqual(finished.primary, .lesson)
        XCTAssertEqual(finished.secondary, [.reviewResults(.unitA)])
    }

    func testDueFreshQuestionsLeadAndUpcomingOnesOnlyGiveTheirDay() throws {
        var unit = TableCourseProgress(unit: .allIns)
        while unit.phase != .finished {
            if let activity = unit.activity, !activity.isExample, !unit.revealed {
                XCTAssertTrue(unit.apply(.select(try XCTUnwrap(activity.correctChoice))))
                XCTAssertTrue(unit.apply(.submit))
            } else {
                XCTAssertTrue(unit.apply(.advance))
            }
        }
        var state = ProgressState(tableCourse: [unit.unit.rawValue: unit])
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let noon = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 12, day: 2, hour: 12)))
        state.scheduleMasteryReview(for: unit, now: noon)
        let before = step(state)
        XCTAssertEqual(before.primary, .lesson)
        XCTAssertEqual(before.freshQuestionsOpen, tomorrow)
        let due = step(state, on: tomorrow)
        guard case .freshQuestions(let count) = due.primary else { return XCTFail("\(due.primary)") }
        XCTAssertGreaterThan(count, 0)
        XCTAssertNil(due.freshQuestionsOpen)
    }

    func testTheOpeningGuideComesFirst() {
        var state = ProgressState()
        state.pendingFirstLesson = FirstLessonSnapshot(variationSeed: 3)
        XCTAssertEqual(step(state, legacyDue: 2).primary, .resumeOpening)
    }

    func testReviewHistoryRecordsFirstAnswersAndCorrectionsOnlyWhenGraded() throws {
        var state = ProgressState()
        var review = try XCTUnwrap(CourseReviewSession(scope: .unitA, eligibleSkills: [.privateCards], seed: 9))
        let activity = try XCTUnwrap(review.activity)
        let right = try XCTUnwrap(activity.correctChoice)
        let wrong = try XCTUnwrap(activity.choices(in: .english).indices.first { $0 != right })

        var previous = review
        XCTAssertTrue(review.apply(.select(wrong)))
        state.recordReviewAnswer(from: previous, to: review, day: today)
        XCTAssertNil(state.reviewHistory, "a selection is not an answer")
        previous = review
        XCTAssertTrue(review.apply(.submit))
        state.recordReviewAnswer(from: previous, to: review, day: today)
        state.recordReviewAnswer(from: review, to: review, day: today)
        XCTAssertEqual(state.reviewHistory?.count, 1, "re-saving a revealed answer adds nothing")

        XCTAssertTrue(review.apply(.advance))
        XCTAssertEqual(review.phase, .retry)
        XCTAssertTrue(review.apply(.select(right)))
        previous = review
        XCTAssertTrue(review.apply(.submit))
        state.recordReviewAnswer(from: previous, to: review, day: tomorrow)
        XCTAssertEqual(state.reviewHistory, [
            ReviewAnswerRecord(day: today, source: .courseReview, skill: .privateCards, firstTry: true, correct: false),
            ReviewAnswerRecord(day: tomorrow, source: .courseReview, skill: .privateCards, firstTry: false, correct: true),
        ])

        let evidence = LearningEvidence(state: state)
        XCTAssertEqual(evidence.reviewFirstAnswers, .init(right: 0, total: 1))
        XCTAssertEqual(evidence.sameQuestionAgain, .init(right: 1, total: 1))
        XCTAssertEqual(evidence.historySince, today)
    }

    func testReviewHistoryKeepsTheNewestAnswersAtTheCap() {
        var state = ProgressState()
        state.reviewHistory = (0..<ProgressState.reviewHistoryCap).map { _ in
            ReviewAnswerRecord(day: today, source: .courseReview, skill: .privateCards, firstTry: true, correct: false)
        }
        var review = CourseReviewSession(scope: .unitA, eligibleSkills: [.privateCards], seed: 9)!
        let previous = review
        _ = review.apply(.select(review.activity!.correctChoice!))
        let selected = review
        _ = review.apply(.submit)
        state.recordReviewAnswer(from: selected, to: review, day: tomorrow)
        XCTAssertEqual(state.reviewHistory?.count, ProgressState.reviewHistoryCap)
        XCTAssertEqual(state.reviewHistory?.last?.day, tomorrow)
        XCTAssertTrue(previous.selection == nil)
    }

    func testEvidenceCountsFinishedCourseLessonsAndPilotSkills() throws {
        var state = ProgressState()
        state.reviewHistory = [
            ReviewAnswerRecord(day: today, source: .freshQuestions, skill: .d5, firstTry: true, correct: true),
            ReviewAnswerRecord(day: today, source: .courseReview, skill: .h3, firstTry: true, correct: false),
            ReviewAnswerRecord(day: today, source: .missedTopics, skill: .journeyPosition, firstTry: true, correct: true),
        ]
        let evidence = LearningEvidence(state: state)
        XCTAssertEqual(evidence.pilot[.callPrice], .init(right: 1, total: 2))
        XCTAssertEqual(evidence.pilot[.position], .init(right: 1, total: 1))
        XCTAssertEqual(evidence.pilot[.handRankings], .init())
        XCTAssertEqual(evidence.lessonCount, LearnPath(state: state).lessonCount)
        XCTAssertTrue(evidence.hasCourseHistory)
        XCTAssertFalse(LearningEvidence(state: ProgressState()).hasCourseHistory)
    }

    func testSchemaNineteenCannotCarryReviewHistoryOrAReplayReturn() throws {
        var history = ProgressState(schemaVersion: 20)
        history.reviewHistory = [ReviewAnswerRecord(day: today, source: .courseReview, skill: .d5,
                                                    firstTry: true, correct: true)]
        var replay = ProgressState(schemaVersion: 20)
        replay.replayReturn = ReplayReturnPoint(handID: "h1", page: 2)
        for state in [history, replay] {
            var object = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(state)) as? [String: Any])
            XCTAssertNoThrow(try JSONDecoder().decode(ProgressState.self,
                                                      from: JSONSerialization.data(withJSONObject: object)))
            object["schemaVersion"] = 19
            XCTAssertThrowsError(try JSONDecoder().decode(ProgressState.self,
                                                          from: JSONSerialization.data(withJSONObject: object)))
        }
    }
}
