// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import Foundation

/// One graded review answer, kept after the review closes (schema 20). Before schema 20,
/// Done deleted closed course reviews. A saved one-pair follow-up may still have its grade.
public struct ReviewAnswerRecord: Codable, Equatable, Sendable {
    public enum Source: String, Codable, Sendable {
        /// Fresh questions on a lesson, a unit or every finished topic.
        case courseReview
        /// The next-day fresh questions a mastery unit schedules.
        case freshQuestions
        /// Missed topics from the completion practice, on new hands.
        case missedTopics
        case pairFollowUp
    }

    /// Older one-pair follow-ups kept their grade without the day of submission.
    public let day: DayKey?
    public let source: Source
    /// `CourseReviewSkill.rawValue`.
    public let skill: String
    /// The first answer to the question, alone. A correction is `false`.
    public let firstTry: Bool
    /// Only an exact answer is correct.
    public let correct: Bool

    public init(day: DayKey?, source: Source, skill: CourseReviewSkill, firstTry: Bool, correct: Bool) {
        self.day = day; self.source = source; self.skill = skill.rawValue
        self.firstTry = firstTry; self.correct = correct
    }

    public var reviewSkill: CourseReviewSkill? { CourseReviewSkill(rawValue: skill) }

    func isValid(schema: Int) -> Bool {
        guard reviewSkill != nil, day.map({ DayKey(raw: $0.raw) != nil }) ?? true else { return false }
        if source == .pairFollowUp { return schema >= 21 && reviewSkill == .pairComparison && firstTry }
        return day != nil
    }
}

/// The saved replay frame an optional practice question left from (schema 20), so the
/// learner returns to the same hand and decision even after the app is closed.
public struct ReplayReturnPoint: Codable, Equatable, Sendable {
    /// `QuickPlaySession.id`.
    public let sessionID: String
    public let handID: String
    /// The hand coach's page: one per decision, then the summary.
    public let page: Int

    public init(sessionID: String, handID: String, page: Int) {
        self.sessionID = sessionID; self.handID = handID; self.page = page
    }

    /// The frame may name a game that was since pruned; Play hides and clears such a
    /// point instead of refusing the file.
    var isValid: Bool {
        !sessionID.isEmpty && !handID.isEmpty && (0...ReplayReturnPoint.maximumPage).contains(page)
    }
    static let maximumPage = 1_000
}

public extension ProgressState {
    var unfinishedReplayReview: CourseReviewSession? {
        guard let courseReview, case .replay = courseReview.scope,
              courseReview.phase != .finished else { return nil }
        return courseReview
    }

    /// Newest answers win; about 30 KB at the cap.
    static let reviewHistoryCap = 400

    /// Records the answer a review action just graded, if it graded one. Called in the
    /// same commit that saves the review, so the record and the answer agree.
    mutating func recordReviewAnswer(from previous: CourseReviewSession, to updated: CourseReviewSession,
                                     day: DayKey) {
        guard !previous.revealed, updated.revealed, let correct = updated.answeredCorrectly,
              let skill = updated.currentSkill,
              previous.phase == .question || previous.phase == .retry else { return }
        recordCourseReviewAnswer(scope: updated.scope, skill: skill, day: day,
                                 firstTry: previous.phase == .question, correct: correct)
    }

    /// A checked card correction leaves the review's original grade intact.
    mutating func recordCheckedReviewCorrection(in session: CourseReviewSession, correct: Bool, day: DayKey) {
        guard session.answeredCorrectly == false, let skill = session.currentSkill,
              session.activity?.pick != nil else { return }
        recordCourseReviewAnswer(scope: session.scope, skill: skill, day: day, firstTry: false, correct: correct)
    }

    private mutating func recordCourseReviewAnswer(scope: CourseReviewScope, skill: CourseReviewSkill, day: DayKey,
                                                   firstTry: Bool, correct: Bool) {
        let source: ReviewAnswerRecord.Source = switch scope {
        case .spacedMastery: .freshQuestions
        case .journeyPractice: .missedTopics
        default: .courseReview
        }
        appendReviewAnswer(.init(day: day, source: source, skill: skill, firstTry: firstTry, correct: correct))
    }

    mutating func recordPairFollowUp(_ kind: PairLessonFollowUpKind, from previous: PairLessonFollowUpProgress,
                                     to updated: PairLessonFollowUpProgress, day: DayKey) {
        guard previous.attempt(for: kind)?.correct == nil, let correct = updated.attempt(for: kind)?.correct else { return }
        appendReviewAnswer(.init(day: day, source: .pairFollowUp, skill: .pairComparison, firstTry: true, correct: correct))
    }

    private mutating func appendReviewAnswer(_ record: ReviewAnswerRecord) {
        var history = reviewHistory ?? []
        history.append(record)
        if history.count > Self.reviewHistoryCap { history.removeFirst(history.count - Self.reviewHistoryCap) }
        reviewHistory = history
    }
}
