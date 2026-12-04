// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import Foundation

/// The app's one answer to "what next?" (owner, 2026-12-02). Learn and Progress both
/// read it, so they can never disagree. The first matching rule wins. Open-ended
/// reviews (older skill review, missed topics, results waiting) are offered beside the
/// lesson rather than blocking it, since they can recur without end.
public struct LearnNextStep: Equatable, Sendable {
    public enum Primary: Equatable, Sendable {
        /// The opening guide was skipped or left partway.
        case resumeOpening
        /// An unfinished course review: its saved question.
        case resumeCourseReview(CourseReviewScope)
        /// An unfinished older skill review.
        case resumeSkillReview
        case resumePairLesson
        case resumeLesson(LearnPathLesson)
        /// A started one-pair follow-up question.
        case resumePairFollowUp(PairLessonFollowUpKind)
        /// Next-day fresh questions are due.
        case freshQuestions(count: Int)
        /// A one-pair follow-up is available.
        case pairFollowUp(PairLessonFollowUpKind)
        /// The deck's current lesson.
        case lesson
        /// Every lesson is done and nothing is due.
        case courseComplete
    }

    public enum Secondary: Equatable, Sendable {
        case reviewResults(CourseReviewScope)
        /// A finished older skill review whose summary is still open.
        case skillReviewResults
        case skillReview(count: Int)
        case missedTopics(count: Int)
    }

    public let primary: Primary
    public let secondary: [Secondary]
    /// When next-day fresh questions open, if some are scheduled and none is due yet.
    public let freshQuestionsOpen: DayKey?

    /// - Parameters:
    ///   - courseDay: the local day reviews are scheduled in (`ProgressionModel.courseReviewDay`).
    ///   - pairDay: the local day the one-pair follow-up uses.
    ///   - legacyDue: older skills due now (`ReviewQueue.dueConcepts`).
    public init(state: ProgressState, courseDay: DayKey, pairDay: DayKey, legacyDue: Int, path suppliedPath: LearnPath? = nil) {
        let review = state.courseReview
        let finished = review.map { $0.phase == .finished } ?? false
        // Results answered before schema 20 are not in history: they wait for Done.
        let unrecorded = finished && review?.seed == state.reviewOpenAtUpgrade
        // A finished next-day review's appointments are answered, not fresh.
        var due = state.masteryReviewDue(on: courseDay)
        if let review, finished, review.scope == .spacedMastery { due.removeAll(where: review.skills.contains) }
        let freshDue = due.count
        let skillReview = state.activeReviewSession
        let skillReviewOpen = skillReview.map { $0.phase != .finished } ?? false
        let pair = state.pairLessonFollowUp
        let pairStarted = PairLessonFollowUpKind.allCases.first { kind in
            pair?.isAvailable(kind, on: pairDay) == true && pair?.attempt(for: kind)?.selection != nil
        }
        let pairAvailable = [PairLessonFollowUpKind.fresh, .review].first { pair?.isAvailable($0, on: pairDay) == true }
        let path = suppliedPath ?? LearnPath(state: state)

        if state.pendingFirstLesson != nil {
            primary = .resumeOpening
        } else if let review, !finished || unrecorded {
            primary = .resumeCourseReview(review.scope)
        } else if skillReviewOpen {
            primary = .resumeSkillReview
        } else if let pairStarted {
            primary = .resumePairFollowUp(pairStarted)
        } else if path.currentUnit.cards.contains(where: { $0.status == .current && $0.resumes }) {
            primary = .lesson
        } else if let card = path.units.lazy.flatMap(\.cards).first(where: { $0.status == .started }) {
            primary = .resumeLesson(card.lesson)
        } else if let pairLesson = state.pairLesson, pairLesson.phase != .finished {
            primary = .resumePairLesson
        } else if let optional = state.availableOptionalTableUnits
            .lazy.compactMap({ state.progress(in: $0) }).first(where: { $0.phase != .finished }) {
            primary = .resumeLesson(.table(optional.lesson))
        } else if freshDue > 0 {
            // Starting them closes a finished review; its answers are already in history.
            primary = .freshQuestions(count: freshDue)
        } else if let pairAvailable {
            primary = .pairFollowUp(pairAvailable)
        } else if !path.isComplete {
            primary = .lesson
        } else {
            primary = .courseComplete
        }

        var secondary: [Secondary] = []
        if let review, finished, !unrecorded { secondary.append(.reviewResults(review.scope)) }
        if skillReview != nil, !skillReviewOpen { secondary.append(.skillReviewResults) }
        else if legacyDue > 0, !skillReviewOpen { secondary.append(.skillReview(count: legacyDue)) }
        // Missed topics open only when no other review holds the one saved slot.
        let missed = CourseReviewSession.eligibleSkills(in: state, scope: .journeyPractice, today: courseDay).count
        if missed > 0, review == nil || (finished && !unrecorded) { secondary.append(.missedTopics(count: missed)) }
        self.secondary = secondary

        let upcoming = state.masteryReview?.filter { id, appointment in
            !appointment.finished && appointment.dueDay > courseDay
                && !(finished && review?.scope == .spacedMastery && review?.skills.contains { $0.id == id } == true)
        }.map(\.value.dueDay)
        freshQuestionsOpen = freshDue == 0 ? upcoming?.min() : nil
    }
}


/// What Progress can say from saved data, with every count's denominator. Only exact
/// answers count as right; answers with help are never counted as right.
public struct LearningEvidence: Equatable, Sendable {
    public struct Tally: Equatable, Sendable {
        public var right: Int
        public var total: Int
        public init(right: Int = 0, total: Int = 0) { self.right = right; self.total = total }
        mutating func add(_ correct: Bool) { total += 1; if correct { right += 1 } }
        mutating func add(right: Int, of total: Int) { self.right += right; self.total += total }
    }

    /// Below this many answers, a count reads "so far" (owner, 2026-12-02).
    public static let sparseBelow = 5

    public enum PilotSkill: String, CaseIterable, Sendable {
        case handRankings, callPrice, position

        public func contains(_ skill: CourseReviewSkill) -> Bool {
            switch self {
            case .handRankings: [.pairBeatsHighCard, .pairComparison, .twoPair, .threeOfAKind, .straight, .flush,
                                 .fullHouse, .fourOfAKind, .straightFlush, .bestFive, .kickers, .highCardRanks,
                                 .twoPairRanks, .fullHouseRanks, .boardPlays, .journeyShowdown].contains(skill)
            case .callPrice: [.d5, .h2, .h3, .h4, .h5, .h6, .journeyPrice].contains(skill)
            case .position: [.c1, .c2, .c3, .c7, .c8, .c9, .e5, .journeyPosition].contains(skill)
            }
        }
    }

    public let lessonsDone: Int
    public let lessonCount: Int
    public let unitNumber: Int
    public let unit: LearnPathUnit
    /// First answers inside lessons, alone.
    public let lessonFirstAnswers: Tally
    /// Answers to the same question again after a miss (lessons and reviews).
    public let sameQuestionAgain: Tally
    /// First answers to new hands in the most recent saved review history.
    public let reviewFirstAnswers: Tally
    /// Answers given after opening help. Only the one-pair lesson records it.
    public let pairLessonAnswersWithHelp: Int
    public let pairSoloAnswers: Int
    public let includesUndatedReviews: Bool
    public let pilot: [PilotSkill: Tally]
    /// The first review day kept, if any; earlier reviews were not saved.
    public let historySince: DayKey?

    public var hasCourseHistory: Bool {
        lessonsDone > 0 || lessonFirstAnswers.total > 0 || reviewFirstAnswers.total > 0
    }

    public init(state: ProgressState, path suppliedPath: LearnPath? = nil) {
        let path = suppliedPath ?? LearnPath(state: state)
        lessonCount = path.lessonCount
        lessonsDone = path.scoredLessonCount
        unitNumber = path.currentUnit.number
        unit = path.currentUnit.unit

        var first = Tally(), again = Tally(), review = Tally()
        func addOpen(_ open: (firstRight: Int, first: Int, retryRight: Int, retries: Int)?) {
            guard let open else { return }
            first.add(right: open.firstRight, of: open.first); again.add(right: open.retryRight, of: open.retries)
        }
        for r in state.unitA?.completedResults ?? [] {
            first.add(right: r.firstRight, of: r.questionCount); again.add(right: r.retryRight, of: r.retryCount)
        }
        addOpen(state.unitA?.openLessonTally)
        // The one-pair lesson keeps each answer, its help and its retries; Unit B's B2
        // summary stands in only when no detailed attempt is saved.
        let pair = state.pairLesson
        for r in state.unitB?.completedResults ?? [] where !(r.lesson == .pairComparison && pair != nil) {
            first.add(right: r.firstRight, of: r.questionCount); again.add(right: r.retryRight, of: r.retryCount)
        }
        addOpen(state.unitB?.openLessonTally)
        let prior = state.priorPairLessonAnswers
        if let prior {
            first.add(right: prior.firstRight, of: prior.independent)
            again.add(right: prior.retryRight, of: prior.retries)
        }
        if let pair {
            first.add(right: pair.firstRight, of: pair.independentSoloCount)
            again.add(right: pair.retryRight, of: pair.retryAnsweredCount)
        }
        for progress in (state.tableCourse ?? [:]).values {
            for r in progress.completedResults {
                first.add(right: r.firstRight, of: r.questionCount); again.add(right: r.retryRight, of: r.retryCount)
            }
            addOpen(progress.openLessonTally)
        }
        var pilot = Dictionary(uniqueKeysWithValues: PilotSkill.allCases.map { ($0, Tally()) })
        for record in state.reviewHistory ?? [] {
            guard let skill = record.reviewSkill else { continue }
            if record.firstTry {
                review.add(record.correct)
                for p in PilotSkill.allCases where p.contains(skill) { pilot[p]?.add(record.correct) }
            } else {
                again.add(record.correct)
            }
        }
        lessonFirstAnswers = first
        sameQuestionAgain = again
        reviewFirstAnswers = review
        self.pilot = pilot
        pairLessonAnswersWithHelp = (pair?.assistedSoloCount ?? 0) + (prior?.assisted ?? 0)
        pairSoloAnswers = pairLessonAnswersWithHelp + (pair?.independentSoloCount ?? 0) + (prior?.independent ?? 0)
        historySince = state.reviewHistory?.compactMap(\.day).min()
        includesUndatedReviews = state.reviewHistory?.contains { $0.day == nil } == true
    }
}
