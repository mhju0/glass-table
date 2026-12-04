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

        var started = UnitAProgress()
        XCTAssertTrue(started.apply(.advance))
        var paused = state
        paused.unitA = started
        XCTAssertEqual(step(paused, on: tomorrow).primary, .lesson)
        var waiting = state
        waiting.courseReview = try finishedReview()
        let behindResults = step(waiting, on: tomorrow)
        XCTAssertEqual(behindResults.primary, .freshQuestions(count: count),
                       "results waiting must not hide due fresh questions")
        XCTAssertEqual(behindResults.secondary, [.reviewResults(.unitA)])
    }

    func testOutOfOrderLessonResumesItsOwnCardWithoutMovingTheCourse() throws {
        var later = TableCourseProgress(unit: .turns)
        XCTAssertTrue(later.apply(.advance))
        XCTAssertTrue(later.apply(.select(try XCTUnwrap(later.activity?.correctChoice))))
        let state = ProgressState(tableCourse: [later.unit.rawValue: later])
        XCTAssertEqual(LearnPath(state: state).currentUnit.unit, .unitA)
        XCTAssertEqual(step(state).primary, .resumeLesson(.table(later.lesson)))
    }

    func testOptionalTableLessonsResumeOutsideTheRecommendedCourse() {
        for unit in TableCourseUnit.electives {
            var progress = TableCourseProgress(unit: unit)
            XCTAssertTrue(progress.apply(.advance))
            let state = ProgressState(tableCourse: [unit.rawValue: progress])
            XCTAssertEqual(step(state).primary, .resumeLesson(.table(progress.lesson)))
            XCTAssertEqual(LearnPath(state: state).currentUnit.unit, .unitA)
        }
        let lockedHand = ProgressState(tableCourse: ["milestone": TableCourseProgress(unit: .milestone)])
        XCTAssertEqual(step(lockedHand).primary, .lesson)
    }

    func testPairFollowUpLeadsUntilAnsweredAndCountsAsReviewEvidence() throws {
        var lesson = PairLessonProgress(seed: 17)
        XCTAssertTrue(lesson.apply(.advance))
        for index in 0..<10 {
            let question = try XCTUnwrap(lesson.currentQuestion)
            if index == 2 { XCTAssertTrue(lesson.apply(.hint)); XCTAssertTrue(lesson.apply(.hint)) }
            XCTAssertTrue(lesson.apply(.select(question.winner)))
            XCTAssertTrue(lesson.apply(.submit))
            XCTAssertTrue(lesson.apply(.advance))
        }
        XCTAssertEqual(lesson.phase, .finished)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Asia/Seoul"))
        let now = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-11-23T03:00:00Z"))
        let day = PairLessonFollowUpProgress.localDay(at: now, calendar: calendar)
        let next = try XCTUnwrap(DayKey(raw: "2026-11-24"))
        var followUp = PairLessonFollowUpProgress.recordingCompletion(of: lesson, previous: nil, at: now,
                                                                      calendar: calendar)
        var state = ProgressState()
        state.pairLesson = lesson
        state.pairLessonFollowUp = followUp
        XCTAssertEqual(step(state, on: day).primary, .pairFollowUp(.fresh))

        let attempt = try XCTUnwrap(followUp.attempt(for: .fresh))
        let wrong: PairLessonSide = attempt.question.winner == .learner ? .opponent : .learner
        XCTAssertTrue(followUp.apply(.select(wrong), to: .fresh, today: day))
        state.pairLessonFollowUp = followUp
        XCTAssertEqual(step(state, on: day).primary, .resumePairFollowUp(.fresh))

        let selected = followUp
        XCTAssertTrue(followUp.apply(.submit, to: .fresh, today: day))
        state.recordPairFollowUp(.fresh, from: selected, to: followUp, day: day)
        state.pairLessonFollowUp = followUp
        XCTAssertEqual(LearningEvidence(state: state).reviewFirstAnswers.total, 1)
        let revealed = followUp
        XCTAssertTrue(followUp.apply(.advance, to: .fresh, today: day))
        state.recordPairFollowUp(.fresh, from: revealed, to: followUp, day: day)
        state.pairLessonFollowUp = followUp
        XCTAssertEqual(step(state, on: day).primary, .lesson, "a finished question never stays as a resume item")
        XCTAssertEqual(step(state, on: next).primary, .pairFollowUp(.review))

        let evidence = LearningEvidence(state: state)
        XCTAssertEqual(evidence.reviewFirstAnswers, .init(right: 0, total: 1))
        XCTAssertEqual(evidence.pilot[.handRankings], .init(right: 0, total: 1))
        XCTAssertEqual(evidence.pairLessonAnswersWithHelp, 1)
        XCTAssertEqual(evidence.pairSoloAnswers, 8)
        state.keepCompletedPairAnswers(lesson)
        XCTAssertTrue(lesson.restart(seed: 91))
        state.pairLesson = lesson
        state.pairLessonFollowUp = nil
        let restarted = LearningEvidence(state: state)
        XCTAssertEqual(restarted.lessonFirstAnswers, evidence.lessonFirstAnswers)
        XCTAssertEqual(restarted.pairSoloAnswers, evidence.pairSoloAnswers)
        XCTAssertEqual(restarted.pairLessonAnswersWithHelp, 1)
        XCTAssertEqual(restarted.reviewFirstAnswers, evidence.reviewFirstAnswers)
    }

    func testReplayHasOneQuestionAndOrdinaryLessonReviewStillHasThree() throws {
        for skill in [CourseReviewSkill.d5, .bestFive] {
            let replay = try XCTUnwrap(CourseReviewSession(scope: .replay(skill), eligibleSkills: [skill], seed: 9))
            XCTAssertEqual(replay.itemCount, 1)
            XCTAssertEqual(CourseReviewSession(scope: .lesson(skill), eligibleSkills: [skill], seed: 9)?.itemCount, 3)
            XCTAssertFalse(replay.isValid(in: ProgressState(schemaVersion: 20)))
        }
        XCTAssertNil(CourseReviewSession(scope: .replay(.privateCards), eligibleSkills: [.privateCards], seed: 9))
    }

    private func finishedReview() throws -> CourseReviewSession {
        var review = try XCTUnwrap(CourseReviewSession(scope: .unitA, eligibleSkills: [.privateCards], seed: 4))
        while review.phase != .finished {
            if !review.revealed, let activity = review.activity, review.phase != .setResults {
                XCTAssertTrue(review.apply(.select(try XCTUnwrap(activity.correctChoice))))
                XCTAssertTrue(review.apply(.submit))
            }
            XCTAssertTrue(review.apply(.advance))
        }
        return review
    }

    func testAFinishedSkillReviewIsSecondaryAndBlocksNothing() {
        var state = ProgressState()
        var snapshot = ReviewSessionSnapshot(id: "r", seed: 1, scheduledConcepts: ["potOdds"])
        state.activeReviewSession = snapshot
        XCTAssertEqual(step(state, legacyDue: 2).primary, .resumeSkillReview)
        XCTAssertEqual(step(state, legacyDue: 2).secondary, [])
        snapshot.phase = .finished
        state.activeReviewSession = snapshot
        let finished = step(state, legacyDue: 2)
        XCTAssertEqual(finished.primary, .lesson)
        XCTAssertEqual(finished.secondary, [.skillReviewResults])
    }

    func testFinishedNextDayQuestionsAreNotFreshAgain() throws {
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
        let due = state.masteryReviewDue(on: tomorrow)
        var review = try XCTUnwrap(CourseReviewSession(scope: .spacedMastery, eligibleSkills: due, seed: 3))
        while review.phase != .finished {
            if !review.revealed, let activity = review.activity, review.phase != .setResults {
                XCTAssertTrue(review.apply(.select(try XCTUnwrap(activity.correctChoice))))
                XCTAssertTrue(review.apply(.submit))
            }
            XCTAssertTrue(review.apply(.advance))
        }
        state.courseReview = review
        let next = step(state, on: tomorrow)
        XCTAssertEqual(next.primary, .lesson, "answered appointments are not fresh questions")
        XCTAssertEqual(next.secondary, [.reviewResults(.spacedMastery)])
        XCTAssertNil(next.freshQuestionsOpen)
    }

    func testResultsAnsweredBeforeSchemaTwentyWaitForDone() throws {
        var state = ProgressState()
        let review = try finishedReview()
        state.courseReview = review
        state.reviewOpenAtUpgrade = review.seed
        let next = step(state)
        XCTAssertEqual(next.primary, .resumeCourseReview(.unitA), "unrecorded results are never closed silently")
        XCTAssertEqual(next.secondary, [])
    }

    func testTheOnePairLessonCountsItsOwnAnswersOnce() throws {
        var lesson = PairLessonProgress(seed: 17)
        XCTAssertTrue(lesson.apply(.advance))
        for index in 0..<10 {
            let question = try XCTUnwrap(lesson.currentQuestion)
            if index == 2 { XCTAssertTrue(lesson.apply(.hint)) }
            XCTAssertTrue(lesson.apply(.select(question.winner)))
            XCTAssertTrue(lesson.apply(.submit))
            XCTAssertTrue(lesson.apply(.advance))
        }
        var state = ProgressState()
        state.pairLesson = lesson
        let evidence = LearningEvidence(state: state)
        XCTAssertEqual(evidence.lessonFirstAnswers, .init(right: 7, total: 7), "help answers are left out")
        XCTAssertEqual(evidence.pairLessonAnswersWithHelp, 1)
        XCTAssertEqual(TableCourseLesson.h1.reviewSkill, .d5, "the H1 call price reviews as D5, already in the pilot")
    }

    func testASubmittedAnswerInAnOpenLessonCountsButASelectionDoesNot() throws {
        var unit = UnitAProgress()
        XCTAssertTrue(unit.apply(.advance))
        let activity = try XCTUnwrap(unit.activity)
        XCTAssertTrue(unit.apply(.select(try XCTUnwrap(activity.rightIndex))))
        var state = ProgressState()
        state.unitA = unit
        XCTAssertEqual(LearningEvidence(state: state).lessonFirstAnswers, .init(), "a selection is not an answer")
        XCTAssertTrue(unit.apply(.submit))
        state.unitA = unit
        XCTAssertEqual(LearningEvidence(state: state).lessonFirstAnswers, .init(right: 1, total: 1))
    }

    func testOpenResultCountsAsCompletedAndEndingsExplorationNeverAddsAMiss() throws {
        var state = ProgressState()
        var unit = UnitAProgress()
        var sawResult = false
        var sawBranch = false
        while unit.phase != .finished {
            if unit.phase == .results, unit.lesson == .privateCards {
                state.unitA = unit
                let path = LearnPath(state: state)
                XCTAssertEqual(path.currentUnit.cards.first?.status, .current)
                XCTAssertNotNil(path.currentUnit.cards.first?.savedScore)
                XCTAssertEqual(LearningEvidence(state: state, path: path).lessonsDone, 1)
                sawResult = true
            }
            if let activity = unit.activity, activity.kind != .example, !unit.revealed {
                XCTAssertTrue(unit.apply(.select(activity.rightIndex ?? 0)))
                state.unitA = unit
                let before = LearningEvidence(state: state).lessonFirstAnswers
                XCTAssertTrue(unit.apply(.submit))
                if activity.kind == .branch {
                    state.unitA = unit
                    XCTAssertEqual(LearningEvidence(state: state).lessonFirstAnswers, before)
                    sawBranch = true
                }
            } else {
                XCTAssertTrue(unit.apply(.advance))
            }
        }
        XCTAssertTrue(sawResult && sawBranch)
    }

    func testStandalonePairAndElectiveResultsOutsideThePath() throws {
        var state = ProgressState()
        var pair = PairLessonProgress(seed: 41)
        XCTAssertTrue(pair.apply(.advance))
        state.pairLesson = pair
        XCTAssertEqual(step(state).primary, .resumePairLesson)
        var elective = TableCourseProgress(unit: .combinations)
        while elective.completedResults.isEmpty {
            if let activity = elective.activity, !activity.isExample, !elective.revealed {
                XCTAssertTrue(elective.apply(.select(try XCTUnwrap(activity.correctChoice))))
                XCTAssertTrue(elective.apply(.submit))
            } else {
                XCTAssertTrue(elective.apply(.advance))
            }
        }
        state.tableCourse = [elective.unit.rawValue: elective]
        XCTAssertEqual(LearnPathUnit.table(.combinations).savedResults(in: state).count, 1)
        XCTAssertEqual(LearnPath(state: state).scoredLessonCount, 0)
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
        state.reviewHistory?.append(.init(day: today, source: .courseReview, skill: .c9, firstTry: true, correct: false))
        let evidence = LearningEvidence(state: state)
        XCTAssertEqual(evidence.pilot[.callPrice], .init(right: 1, total: 2))
        XCTAssertEqual(evidence.pilot[.position], .init(right: 1, total: 2))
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
        replay.replayReturn = ReplayReturnPoint(sessionID: "s1", handID: "h1", page: 2)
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
