// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import Foundation

/// FSRS memory state for one concept (spec §4.5). Shapes only — the scheduler that
/// advances these lives in sub-project 2.
public struct ReviewState: Codable, Equatable, Sendable {
    public var stability: Double     // days
    public var difficulty: Double    // 1...10, FSRS scale
    public var lastReview: Date?
    public var due: Date?
    public var reps: Int
    public var lapses: Int

    public init(stability: Double = 0, difficulty: Double = 5, lastReview: Date? = nil,
                due: Date? = nil, reps: Int = 0, lapses: Int = 0) {
        self.stability = stability; self.difficulty = difficulty
        self.lastReview = lastReview; self.due = due
        self.reps = reps; self.lapses = lapses
    }
}

/// Per-concept mastery and scheduling (spec §4.3, §4.5, §4.6).
public struct ConceptRecord: Codable, Equatable, Sendable {
    public var tier: MasteryTier
    public var review: ReviewState
    public var correct: Int
    public var total: Int
    /// Drives the 3-miss 천천히 offer and the 8-miss stop-drilling rule (spec §4.6).
    public var consecutiveMisses: Int
    /// When 능숙 was reached — the 12h 숙달 cooldown counts from here (spec §4.3).
    public var proficientAt: Date?
    public var masteredAt: Date?

    public init(tier: MasteryTier = .attempted, review: ReviewState = ReviewState(),
                correct: Int = 0, total: Int = 0, consecutiveMisses: Int = 0,
                proficientAt: Date? = nil, masteredAt: Date? = nil) {
        self.tier = tier; self.review = review
        self.correct = correct; self.total = total
        self.consecutiveMisses = consecutiveMisses
        self.proficientAt = proficientAt; self.masteredAt = masteredAt
    }

    public var accuracy: Double { total == 0 ? 0 : Double(correct) / Double(total) }
}

/// Per-node completion. Unlock state is *derived* from the curriculum plus these
/// flags rather than stored, so there is no second source of truth to drift.
public struct NodeRecord: Codable, Equatable, Sendable {
    /// Passed: the pass mark was reached once (`PassMark`). Lessons cleared before the
    /// pass mark existed keep the flag; it is never taken back.
    public var cleared: Bool
    public var clearedAt: Date?
    /// Finished sessions, passed or not.
    public var attempts: Int
    /// The best finished session. Absent in files saved before the pass mark.
    public var best: LessonScore?

    public init(cleared: Bool = false, clearedAt: Date? = nil, attempts: Int = 0,
                best: LessonScore? = nil) {
        self.cleared = cleared; self.clearedAt = clearedAt; self.attempts = attempts
        self.best = best
    }

    /// Keeps the higher share of right answers; a tie keeps the earlier score.
    public mutating func recordScore(_ score: LessonScore) {
        guard let best else { self.best = score; return }
        if score.right * best.questions > best.right * score.questions { self.best = score }
    }

    /// Keeps the score, and passes the node when it reaches the pass mark. A pass is never
    /// taken back.
    public mutating func recordResult(_ score: LessonScore, at date: Date) {
        recordScore(score)
        guard PassMark.passes(right: score.right, questions: score.questions) else { return }
        cleared = true
        if clearedAt == nil { clearedAt = date }
    }
}

/// Questions answered alone and exactly right, out of every question in a session.
public struct LessonScore: Codable, Equatable, Sendable {
    public var right: Int
    public var questions: Int

    public init(right: Int, questions: Int) {
        self.right = right; self.questions = questions
    }
}

/// Spec §7.1: a streak day is "a session including at least one due item", and
/// forgiveness is silent — two auto-equipped freezes with a 48h earn-back.
public struct StreakRecord: Codable, Equatable, Sendable {
    public var current: Int
    public var longest: Int
    public var lastSessionDay: DayKey?
    public var freezesRemaining: Int
    public var lastFreezeEarnedDay: DayKey?

    public static let maxFreezes = 2

    public init(current: Int = 0, longest: Int = 0, lastSessionDay: DayKey? = nil,
                freezesRemaining: Int = StreakRecord.maxFreezes,
                lastFreezeEarnedDay: DayKey? = nil) {
        self.current = current; self.longest = longest
        self.lastSessionDay = lastSessionDay
        self.freezesRemaining = freezesRemaining
        self.lastFreezeEarnedDay = lastFreezeEarnedDay
    }
}

/// A point estimate plus its stated 90% interval, and the truth it was scored against
/// (spec §5.4). Kept alongside the answer so calibration can be recomputed if the
/// scoring rule is ever retuned.
public struct IntervalAnswer: Codable, Equatable, Sendable {
    public var point: Double
    public var lo: Double
    public var hi: Double
    public var truth: Double

    public init(point: Double, lo: Double, hi: Double, truth: Double) {
        self.point = point; self.lo = lo; self.hi = hi; self.truth = truth
    }

    public var containsTruth: Bool { truth >= lo && truth <= hi }
}

/// One graded answer. `interval` is nil for exact concepts, `evLoss` for everything not
/// graded by what the decision cost (decisions.md §D).
///
/// Both are Optionals, so a store written before either existed decodes unchanged —
/// synthesised `Decodable` uses `decodeIfPresent` for Optional properties — and
/// `schemaVersion` does not move.
public struct AnswerRecord: Codable, Equatable, Sendable {
    public var concept: String
    public var at: Date
    public var correct: Bool
    public var interval: IntervalAnswer?
    /// Big blinds given up against the best available option. Never negative.
    public var evLoss: Double?

    public init(concept: Concept, at: Date, correct: Bool,
                interval: IntervalAnswer? = nil, evLoss: Double? = nil) {
        self.concept = concept.rawValue; self.at = at
        self.correct = correct; self.interval = interval; self.evLoss = evLoss
    }
}

/// An ungraded opening guide, saved independently of course evidence.
public struct FirstLessonSnapshot: Codable, Equatable, Sendable {
    public enum Step: String, Codable, Sendable {
        case welcome, example, exampleAnswer, transfer, transferAnswer, checkpoint
        case comparison0, comparison1, comparison2
        case comparisonAnswer0, comparisonAnswer1, comparisonAnswer2
        case actions, wrapUp, pot, blinds, flow, bestFive, teachPair, preference
    }

    public enum Response: Codable, Equatable, Sendable {
        case choice(Int)
        case demonstrated
    }

    public var comparisonVersion: Int
    public var variationSeed: UInt64
    public var step: Step
    public var responses: [Int: Response]

    public init(variationSeed: UInt64, step: Step = .welcome,
                responses: [Int: Response] = [:],
                comparisonVersion: Int = FirstLesson.currentComparisonVersion) {
        self.comparisonVersion = comparisonVersion
        self.variationSeed = variationSeed
        self.step = step
        self.responses = responses
    }

    public var exploredCount: Int { responses.count }
    public var hasExploredAllComparisons: Bool { Set(responses.keys) == Set(0..<5) }
    public var isValid: Bool {
        guard (1...FirstLesson.currentComparisonVersion).contains(comparisonVersion),
              responses.count <= 5, responses.allSatisfy({ index, response in
            guard (0..<5).contains(index) else { return false }
            if case .choice(let choice) = response { return (0...2).contains(choice) }
            return true
        }) else { return false }
        let requiredCount: Int
        switch step {
        case .welcome, .teachPair, .example: requiredCount = 0
        case .exampleAnswer, .transfer: requiredCount = 1
        case .transferAnswer, .checkpoint, .preference, .comparison0: requiredCount = 2
        case .comparisonAnswer0, .comparison1: requiredCount = 3
        case .comparisonAnswer1, .comparison2: requiredCount = 4
        case .comparisonAnswer2, .actions, .wrapUp, .pot, .blinds, .flow, .bestFive:
            requiredCount = 5
        }
        return (0..<requiredCount).allSatisfy { responses[$0] != nil }
    }

    private enum CodingKeys: String, CodingKey { case comparisonVersion, variationSeed, step, responses }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        comparisonVersion = c.contains(.comparisonVersion)
            ? try c.decode(Int.self, forKey: .comparisonVersion) : 1
        variationSeed = try c.decode(UInt64.self, forKey: .variationSeed)
        step = try c.decode(Step.self, forKey: .step)
        responses = try c.decode([Int: Response].self, forKey: .responses)
        guard isValid else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath,
                debugDescription: "Invalid opening guide snapshot"))
        }
    }
}

/// Everything the app persists, as one value type. Schema 2 keeps durable summaries
/// alongside the bounded answer log, so older history is never inferred from a ring.
/// Schema 3 has schema 2's shape; schema 4 adds `lastNodeID`. Schema 5 adds steps
/// (D53): step node ids (`<id>.2`, `<id>.3`), `PracticeRound.level` (format 2),
/// `NodeSessionSnapshot.levels`, `ReviewSessionSnapshot.levels`,
/// `DailyPracticeKey.level` and the table's "table" summaries. Schema 6 adds
/// `pairLesson`. Schema 7 adds `pairLessonFollowUp`. Schema 8 adds `unitA` and schema 9 adds `unitB`.
/// Schema 22 adds the table's optional hidden-style keys (D75): `stylesStartHidden` and
/// `revealedStyleSeats` inside `PracticeTableState`. Schema 23 adds `dailyHandDays`, the days
/// whose daily hand was solved (D78).
/// Any new key or new meaning bumps the schema (ADR 0001).
public struct ProgressState: Codable, Equatable, Sendable {
    public static let currentSchemaVersion = 24
    /// Ring-buffer cap for the answer log. Bounded on purpose — an unbounded history
    /// is the one thing that would make a single-file store the wrong choice.
    public static let answerLogCap = 500

    public var schemaVersion: Int
    /// Keyed by `Concept.rawValue` rather than by `Concept` so a concept retired in a
    /// later version can't make the whole store fail to decode.
    public var concepts: [String: ConceptRecord]
    public var nodes: [String: NodeRecord]
    public var streak: StreakRecord
    public var answers: [AnswerRecord]
    /// Historical builds used this marker for both completion and skipping.
    /// A pre-existing true value does not establish five explored comparisons.
    public var firstLessonCompleted: Bool?
    public var openingDismissed: Bool?
    public var pendingFirstLesson: FirstLessonSnapshot?
    /// The ungraded Hold'em basics lesson. `nil` means not finished yet, which is also
    /// how every file written before the lesson existed reads.
    public var basicsLessonCompleted: Bool?
    /// Monotonic for each local snapshot. Reset/import changes the model epoch too.
    public var revision: Int
    public var detailedTrackingStartedAt: Date?
    public var introducedConcepts: Set<String>
    public var placement: PlacementState?
    public var activeRound: PracticeRound?
    public var activeNodeSession: NodeSessionSnapshot?
    public var activeReviewSession: ReviewSessionSnapshot?
    public var dailySummaries: [DailyPracticeSummary]
    public var recentEvidence: [PracticeEvidence]
    public var tableState: PracticeTableState?
    public var freePlayQuest: FreePlayQuest?
    public var recentHands: [PracticeHandObservation]
    public var quickPlaySessions: [QuickPlaySession]
    public var activeQuickPlaySessionID: String?
    public var processedAttemptIDs: Set<String>
    /// Lessons in a row that went cleanly (positive) or roughly (negative). `nil` in
    /// every file written before learner levels existed, which reads as none.
    public var lessonTrend: Int?
    /// The lesson or challenge most recently started, so Learn can follow a learner who
    /// goes out of order (D52). `nil` in every file before schema 4, which reads as
    /// no record: Learn then marks the suggested lesson as before.
    public var lastNodeID: String?
    public var pairLesson: PairLessonProgress?
    public var priorPairLessonAnswers: PriorPairLessonAnswers?
    public var pairLessonFollowUp: PairLessonFollowUpProgress?
    public var unitA: UnitAProgress?
    public var unitACardDraft: CardOwnershipDraft?
    public var unitB: UnitBProgress?
    public var courseReview: CourseReviewSession?
    public var courseReviewCardDraft: CardOwnershipDraft?
    public var tableCourse: [String: TableCourseProgress]?
    public internal(set) var masteryReview: [String: MasteryReviewAppointment]?
    /// Graded review answers kept after Done (schema 20). `nil` before the first one.
    public var reviewHistory: [ReviewAnswerRecord]?
    /// The replay frame an optional practice question returns to (schema 20).
    public var replayReturn: ReplayReturnPoint?
    /// The seed of a course review that was open when this file reached schema 20. Its
    /// earlier answers are not in `reviewHistory`, so it is never closed silently.
    public var reviewOpenAtUpgrade: UInt64?
    /// Days whose daily hand was answered (schema 23), ascending, at most
    /// `DailyHand.solvedDaysCap`. It records the day only: no answer, grade or mastery.
    public var dailyHandDays: [DayKey]?

    public func solvedDailyHand(on day: DayKey) -> Bool { dailyHandDays?.contains(day) == true }

    public mutating func markDailyHandSolved(_ day: DayKey) {
        let days = Set(dailyHandDays ?? []).union([day]).sorted()
        dailyHandDays = Array(days.suffix(DailyHand.solvedDaysCap))
    }

    public init(schemaVersion: Int = ProgressState.currentSchemaVersion,
                concepts: [String: ConceptRecord] = [:],
                nodes: [String: NodeRecord] = [:],
                streak: StreakRecord = StreakRecord(),
                answers: [AnswerRecord] = [],
                firstLessonCompleted: Bool? = nil, revision: Int = 0,
                detailedTrackingStartedAt: Date? = nil,
                introducedConcepts: Set<String> = [], placement: PlacementState? = nil,
                activeRound: PracticeRound? = nil,
                activeNodeSession: NodeSessionSnapshot? = nil,
                activeReviewSession: ReviewSessionSnapshot? = nil,
                dailySummaries: [DailyPracticeSummary] = [],
                recentEvidence: [PracticeEvidence] = [],
                tableState: PracticeTableState? = nil,
                freePlayQuest: FreePlayQuest? = nil,
                recentHands: [PracticeHandObservation] = [],
                quickPlaySessions: [QuickPlaySession] = [],
                activeQuickPlaySessionID: String? = nil,
                processedAttemptIDs: Set<String> = [],
                basicsLessonCompleted: Bool? = nil,
                openingDismissed: Bool? = nil,
                pendingFirstLesson: FirstLessonSnapshot? = nil,
                pairLesson: PairLessonProgress? = nil,
                pairLessonFollowUp: PairLessonFollowUpProgress? = nil,
                unitA: UnitAProgress? = nil,
                unitB: UnitBProgress? = nil,
                courseReview: CourseReviewSession? = nil,
                tableCourse: [String: TableCourseProgress]? = nil) {
        self.schemaVersion = schemaVersion; self.concepts = concepts
        self.nodes = nodes; self.streak = streak; self.answers = answers
        self.firstLessonCompleted = firstLessonCompleted
        self.openingDismissed = openingDismissed
        self.pendingFirstLesson = pendingFirstLesson
        self.revision = revision
        self.detailedTrackingStartedAt = detailedTrackingStartedAt
        self.introducedConcepts = introducedConcepts
        self.placement = placement; self.activeRound = activeRound
        self.activeNodeSession = activeNodeSession
        self.activeReviewSession = activeReviewSession
        self.dailySummaries = dailySummaries; self.recentEvidence = recentEvidence
        self.tableState = tableState; self.recentHands = recentHands
        self.freePlayQuest = freePlayQuest
        self.quickPlaySessions = quickPlaySessions
        self.activeQuickPlaySessionID = activeQuickPlaySessionID
        self.processedAttemptIDs = processedAttemptIDs
        self.basicsLessonCompleted = basicsLessonCompleted
        self.pairLesson = pairLesson
        self.pairLessonFollowUp = pairLessonFollowUp
        self.unitA = unitA
        self.unitB = unitB
        self.courseReview = courseReview
        self.tableCourse = tableCourse
    }

    private enum CodingKeys: String, CodingKey {
        case schemaVersion, concepts, nodes, streak, answers, firstLessonCompleted
        case revision, detailedTrackingStartedAt, introducedConcepts, placement
        case activeRound, activeNodeSession, activeReviewSession, dailySummaries, recentEvidence,
             tableState, freePlayQuest, recentHands, quickPlaySessions, activeQuickPlaySessionID
        case processedAttemptIDs, basicsLessonCompleted, lessonTrend, openingDismissed, pendingFirstLesson
        case lastNodeID, pairLesson, pairLessonFollowUp, unitA, unitB, courseReview, tableCourse, masteryReview
        case unitACardDraft, courseReviewCardDraft
        case reviewHistory, replayReturn, reviewOpenAtUpgrade, priorPairLessonAnswers, dailyHandDays
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try c.decode(Int.self, forKey: .schemaVersion)
        if schemaVersion < 23, c.contains(.dailyHandDays) {
            throw DecodingError.dataCorruptedError(forKey: .dailyHandDays, in: c,
                debugDescription: "Daily hand days require schema 23 or newer")
        }
        if schemaVersion < 21, c.contains(.priorPairLessonAnswers) {
            throw DecodingError.dataCorruptedError(forKey: .priorPairLessonAnswers, in: c,
                debugDescription: "Earlier one-pair answer totals require schema 21 or newer")
        }
        if schemaVersion < 20, c.contains(.reviewHistory) || c.contains(.replayReturn) || c.contains(.reviewOpenAtUpgrade) {
            throw DecodingError.dataCorruptedError(
                forKey: c.contains(.reviewHistory) ? .reviewHistory : c.contains(.replayReturn) ? .replayReturn : .reviewOpenAtUpgrade, in: c,
                debugDescription: "Review history and replay returns require schema 20 or newer")
        }
        if schemaVersion < 18, c.contains(.unitACardDraft) || c.contains(.courseReviewCardDraft) {
            throw DecodingError.dataCorruptedError(
                forKey: c.contains(.unitACardDraft) ? .unitACardDraft : .courseReviewCardDraft, in: c,
                debugDescription: "Card-pick drafts require schema 18 or newer")
        }
        if schemaVersion < 17, c.contains(.freePlayQuest) {
            throw DecodingError.dataCorruptedError(forKey: .freePlayQuest, in: c,
                debugDescription: "Free Play quest progress requires schema 17 or newer")
        }
        if schemaVersion < 6, c.contains(.pairLesson) {
            throw DecodingError.dataCorruptedError(forKey: .pairLesson, in: c,
                debugDescription: "Pair lesson progress requires schema 6 or newer")
        }
        if schemaVersion < 7, c.contains(.pairLessonFollowUp) {
            throw DecodingError.dataCorruptedError(forKey: .pairLessonFollowUp, in: c,
                debugDescription: "Pair lesson follow-up requires schema 7 or newer")
        }
        if schemaVersion < 8, c.contains(.unitA) {
            throw DecodingError.dataCorruptedError(forKey: .unitA, in: c,
                debugDescription: "Unit A progress requires schema 8 or newer")
        }
        if schemaVersion < 9, c.contains(.unitB) {
            throw DecodingError.dataCorruptedError(forKey: .unitB, in: c,
                debugDescription: "Unit B progress requires schema 9 or newer")
        }
        if schemaVersion < 10, c.contains(.courseReview) {
            throw DecodingError.dataCorruptedError(forKey: .courseReview, in: c,
                debugDescription: "On-demand review requires schema 10 or newer")
        }
        if schemaVersion < 11, c.contains(.tableCourse) {
            throw DecodingError.dataCorruptedError(forKey: .tableCourse, in: c,
                debugDescription: "Table course progress requires schema 11 or newer")
        }
        concepts = try c.decode([String: ConceptRecord].self, forKey: .concepts)
        nodes = try c.decode([String: NodeRecord].self, forKey: .nodes)
        streak = try c.decode(StreakRecord.self, forKey: .streak)
        answers = try c.decode([AnswerRecord].self, forKey: .answers)
        firstLessonCompleted = try c.decodeIfPresent(Bool.self, forKey: .firstLessonCompleted)
        openingDismissed = try c.decodeIfPresent(Bool.self, forKey: .openingDismissed)
        pendingFirstLesson = try c.decodeIfPresent(FirstLessonSnapshot.self, forKey: .pendingFirstLesson)
        revision = try c.decodeIfPresent(Int.self, forKey: .revision) ?? 0
        detailedTrackingStartedAt = try c.decodeIfPresent(Date.self,
                                                           forKey: .detailedTrackingStartedAt)
        introducedConcepts = try c.decodeIfPresent(Set<String>.self,
                                                   forKey: .introducedConcepts) ?? []
        placement = try c.decodeIfPresent(PlacementState.self, forKey: .placement)
        activeRound = try c.decodeIfPresent(PracticeRound.self, forKey: .activeRound)
        activeNodeSession = try c.decodeIfPresent(NodeSessionSnapshot.self,
                                                  forKey: .activeNodeSession)
        activeReviewSession = try c.decodeIfPresent(ReviewSessionSnapshot.self,
                                                    forKey: .activeReviewSession)
        dailySummaries = try c.decodeIfPresent([DailyPracticeSummary].self,
                                              forKey: .dailySummaries) ?? []
        recentEvidence = try c.decodeIfPresent([PracticeEvidence].self,
                                               forKey: .recentEvidence) ?? []
        tableState = try c.decodeIfPresent(PracticeTableState.self, forKey: .tableState)
        freePlayQuest = try c.decodeIfPresent(FreePlayQuest.self, forKey: .freePlayQuest)
        recentHands = try c.decodeIfPresent([PracticeHandObservation].self,
                                            forKey: .recentHands) ?? []
        quickPlaySessions = try c.decodeIfPresent([QuickPlaySession].self, forKey: .quickPlaySessions) ?? []
        activeQuickPlaySessionID = try c.decodeIfPresent(String.self, forKey: .activeQuickPlaySessionID)
        processedAttemptIDs = try c.decodeIfPresent(Set<String>.self,
                                                    forKey: .processedAttemptIDs) ?? []
        basicsLessonCompleted = try c.decodeIfPresent(Bool.self, forKey: .basicsLessonCompleted)
        lessonTrend = try c.decodeIfPresent(Int.self, forKey: .lessonTrend)
        lastNodeID = try c.decodeIfPresent(String.self, forKey: .lastNodeID)
        priorPairLessonAnswers = try c.decodeIfPresent(PriorPairLessonAnswers.self, forKey: .priorPairLessonAnswers)
        pairLesson = try c.decodeIfPresent(PairLessonProgress.self, forKey: .pairLesson)
        pairLessonFollowUp = try c.decodeIfPresent(PairLessonFollowUpProgress.self,
                                                   forKey: .pairLessonFollowUp)
        unitA = try c.decodeIfPresent(UnitAProgress.self, forKey: .unitA)
        unitACardDraft = try c.decodeIfPresent(CardOwnershipDraft.self, forKey: .unitACardDraft)
        unitB = try c.decodeIfPresent(UnitBProgress.self, forKey: .unitB)
        courseReview = try c.decodeIfPresent(CourseReviewSession.self, forKey: .courseReview)
        courseReviewCardDraft = try c.decodeIfPresent(CardOwnershipDraft.self, forKey: .courseReviewCardDraft)
        tableCourse = try c.decodeIfPresent([String: TableCourseProgress].self, forKey: .tableCourse)
        masteryReview = try c.decodeIfPresent([String: MasteryReviewAppointment].self, forKey: .masteryReview)
        reviewHistory = try c.decodeIfPresent([ReviewAnswerRecord].self, forKey: .reviewHistory)
        replayReturn = try c.decodeIfPresent(ReplayReturnPoint.self, forKey: .replayReturn)
        reviewOpenAtUpgrade = try c.decodeIfPresent(UInt64.self, forKey: .reviewOpenAtUpgrade)
        dailyHandDays = try c.decodeIfPresent([DayKey].self, forKey: .dailyHandDays)
    }

    public func record(for concept: Concept) -> ConceptRecord {
        concepts[concept.rawValue] ?? ConceptRecord()
    }

    public mutating func updateRecord(for concept: Concept,
                                      _ mutate: (inout ConceptRecord) -> Void) {
        var r = record(for: concept)
        mutate(&r)
        concepts[concept.rawValue] = r
    }

    /// Appends and trims from the front, so the log always holds the newest
    /// `answerLogCap` answers in chronological order.
    public mutating func append(_ answer: AnswerRecord) {
        answers.append(answer)
        if answers.count > Self.answerLogCap {
            answers.removeFirst(answers.count - Self.answerLogCap)
        }
    }
}


public extension ProgressState {
    var availableOptionalTableUnits: [TableCourseUnit] {
        (progress(in: .chips)?.phase == .finished ? [.milestone] : []) + TableCourseUnit.electives
    }

    func progress(in unit: TableCourseUnit) -> TableCourseProgress? {
        tableCourse?[unit.rawValue]
    }
}
