// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import Foundation
import Observation
import GlassTableEngine
import GlassTableDrills

enum ProgressCommandError: Error, Equatable { case staleImport }

/// The app's single window onto the progression core.
///
/// Everything with a rule in it — unlocking, mastery, scheduling, streaks,
/// calibration — lives in `GlassTableDrills` and is tested without a simulator. This
/// type only loads, forwards, and saves, so there is no second place where a rule
/// could quietly disagree with the tested one.
@Observable
@MainActor
final class ProgressionModel {
    private(set) var state = ProgressState()
    var isShowingBrandWelcome = false
    /// Set when the store exists but will not parse. The UI must offer recovery rather
    /// than silently starting the user over (spec §8.2).
    private(set) var unreadable: String?
    /// Failed ordinary saves keep the latest answers in memory for retry or export.
    private(set) var saveError: String?
    /// A session captures this value. Import/reset changes it, rejecting late UI work.
    private(set) var epoch = UUID()
    private var pendingState: ProgressState?
    #if DEBUG
    private var openingSaveFailureConsumed = false
    private var tableSaveFailureConsumed = false
    #endif

    private let store: ProgressionStore
    private let scheduler = FSRSScheduler()

    var recoveryFileURL: URL? {
        guard unreadable != nil, FileManager.default.fileExists(atPath: store.url.path) else {
            return nil
        }
        return store.url
    }

    init(store: ProgressionStore? = nil) {
        let hasInjectedStore = store != nil
        let store = store ?? Self.launchStore()
        self.store = store
        #if DEBUG
        let environment = ProcessInfo.processInfo.environment
        if !hasInjectedStore,
           environment["GT_TEST_STORE_ID"].flatMap(UUID.init(uuidString:)) != nil,
           let nodeID = environment["GT_TEST_PATH_CURRENT_NODE"],
           let index = Curriculum.allNodes.firstIndex(where: { $0.id == nodeID }) {
            var fixture = ProgressState()
            fixture.firstLessonCompleted = true
            // A passed track challenge would take the requested lesson off the suggestions.
            let challenge = Curriculum.track(containing: Curriculum.allNodes[index])?.challenge
            for node in Curriculum.allNodes[..<index] where node != challenge {
                // Every step of it (D53), so the requested lesson is the one suggested.
                for step in Curriculum.lessonSteps(for: node) {
                    fixture.nodes[step.id] = NodeRecord(cleared: true, clearedAt: Date(), attempts: 1)
                }
            }
            state = fixture
            return
        }
        if !hasInjectedStore,
           environment["GT_TEST_STORE_ID"].flatMap(UUID.init(uuidString:)) != nil,
           let name = environment["GT_DEMO_ACTIVITY"] {
            state = NativeActivityFixture.make(name)
            return
        }
        if !hasInjectedStore,
           environment["GT_TEST_STORE_ID"].flatMap(UUID.init(uuidString:)) != nil,
           let rawStep = environment["GT_TEST_OPENING_LEGACY_STEP"],
           let step = FirstLessonSnapshot.Step(rawValue: rawStep),
           [.welcome, .checkpoint, .preference].contains(step) {
            var fixture = ProgressState()
            fixture.pendingFirstLesson = FirstLessonSnapshot(variationSeed: 0, step: step,
                responses: step == .welcome ? [:] : [0: .choice(1), 1: .demonstrated], comparisonVersion: 1)
            state = fixture
            save()
            return
        }
        // GT_DEMO_SEED=1 — a representative mid-path state for screenshot runs.
        // Built through the real types rather than a hand-written JSON fixture, so it
        // can never encode a shape the store would reject.
        if ProcessInfo.processInfo.environment["GT_DEMO_SEED"] != nil {
            state = Self.demoState()
            return
        }
        #endif
        switch store.load() {
        case .fresh:
            // First launch on this build. Fold in any M1 per-drill progress, then
            // persist once so the next launch takes the .loaded path.
            state = LegacyMigration.migrate(from: store.url.deletingLastPathComponent(),
                                            into: ProgressState())
            save()
        case let .loaded(loaded):
            state = loaded
        case let .unreadable(reason):
            unreadable = reason
        }
    }

    private static func launchStore() -> ProgressionStore {
        #if DEBUG
        if let raw = ProcessInfo.processInfo.environment["GT_TEST_STORE_ID"],
           let id = UUID(uuidString: raw) {
            let standard = ProgressionStore.standard().url
            return ProgressionStore(url: standard.deletingLastPathComponent()
                .appendingPathComponent("progression-test-\(id.uuidString).json"))
        }
        #endif
        return .standard()
    }

    // MARK: - reads

    var nextNode: CurriculumNode? { Curriculum.suggestedLesson(in: state) }

    func status(of node: CurriculumNode) -> NodeStatus {
        Curriculum.status(of: node.id, in: state)
    }

    func dueConcepts(now: Date = Date()) -> [Concept] {
        ReviewQueue.dueConcepts(in: state, at: now)
    }

    func reviewSessionConcepts(now: Date = Date()) -> [Concept] {
        ReviewQueue.sessionConcepts(in: state, at: now)
    }

    func record(for concept: Concept) -> ConceptRecord { state.record(for: concept) }

    /// Spec §4.3: skills at Strong or better, never XP and never streak. Counts the
    /// curriculum's skills only, not concepts kept for older saved progress.
    var masteredCount: Int { ProgressOverview.strongCount(in: state) }

    var calibrationHitRate: Double? { Calibration.hitRate(in: state) }

    var calibrationVerdict: Calibration.Verdict? {
        calibrationHitRate.map { Calibration.verdict(hitRate: $0) }
    }

    /// A legacy or imported learner should land where they left off. Unknown concept
    /// and node keys count too because they can be valid history from another build.
    var shouldPresentFirstLesson: Bool {
        guard unreadable == nil else { return false }
        guard state.firstLessonCompleted != true, state.openingDismissed != true else { return false }
        #if DEBUG
        let environment = ProcessInfo.processInfo.environment
        if environment["GT_TEST_FIRST_LESSON"] == "1"
            || environment["GT_DEMO_FIRST_LESSON"] != nil { return true }
        if environment["GT_TEST_FIRST_LESSON"] == "0"
            || environment.keys.contains(where: { $0.hasPrefix("GT_DEMO_") }) {
            return false
        }
        #endif
        return !hasHistoricalActivity
    }

    private var hasHistoricalActivity: Bool {
        !state.concepts.isEmpty || !state.nodes.isEmpty || !state.answers.isEmpty
            || state.streak.current > 0 || state.streak.longest > 0
            || state.streak.lastSessionDay != nil
            || state.streak.lastFreezeEarnedDay != nil
    }

    /// Spec §4.6: three misses in a row means the explanation didn't land.
    func shouldOfferWalkthrough(_ concept: Concept) -> Bool {
        Mastery.shouldOfferWalkthrough(state.record(for: concept))
    }

    /// The count that seeds a concept's next spot. Answers with help add to it, so
    /// opening help, leaving and starting again deals a different spot. Without help
    /// it equals the graded total, keeping earlier seeds unchanged.
    func seedCount(for concept: Concept) -> Int {
        state.record(for: concept).total + state.assistedAttempts(for: concept)
    }

    // MARK: - writes

    enum HelpRoute { case lesson, round, review }

    /// Records that the learner opened help showing the current question's calculation.
    /// Only a question awaiting its answer can be marked; a round's guided "together"
    /// step never is. The UI shows the help only after this returns true.
    @discardableResult
    func markHelpUsed(_ route: HelpRoute, sessionID: String, ordinal: Int,
                      expectedEpoch: UUID) -> Bool {
        guard expectedEpoch == epoch else { return false }
        switch route {
        case .lesson:
            guard let session = state.activeNodeSession, session.id == sessionID,
                  session.phase == .question, session.ordinal == ordinal else { return false }
            if session.helpOrdinal == ordinal { return true }
            return commit { $0.activeNodeSession?.helpOrdinal = ordinal }
        case .round:
            guard let round = state.activeRound, round.id == sessionID,
                  round.introPhase == nil, round.phase == .question,
                  round.ordinal == ordinal else { return false }
            if round.helpOrdinal == ordinal { return true }
            return commit { $0.activeRound?.helpOrdinal = ordinal }
        case .review:
            guard let session = state.activeReviewSession, session.id == sessionID,
                  session.phase == .question, session.ordinal == ordinal else { return false }
            if session.helpOrdinal == ordinal { return true }
            return commit { $0.activeReviewSession?.helpOrdinal = ordinal }
        }
    }

    /// Whether the given question's help was opened. Restored screens read this so
    /// shown totals stay shown.
    func helpUsed(_ route: HelpRoute, sessionID: String, ordinal: Int) -> Bool {
        switch route {
        case .lesson:
            state.activeNodeSession.map { $0.id == sessionID && $0.helpOrdinal == ordinal } ?? false
        case .round:
            state.activeRound.map { $0.id == sessionID && $0.helpOrdinal == ordinal } ?? false
        case .review:
            state.activeReviewSession.map { $0.id == sessionID && $0.helpOrdinal == ordinal } ?? false
        }
    }

    /// One graded answer: counts, miss streak, FSRS schedule, calibration log.
    @discardableResult
    func record(concept: Concept, band: GradeBand, interval: IntervalAnswer? = nil,
                evLoss: Double? = nil, now: Date = Date(),
                attemptID: String? = nil, mode: String = "practice",
                language: LearningLanguage = .korean,
                assisted: Bool = false, eligibleSeconds: Double? = nil,
                expectedEpoch: UUID? = nil) -> Bool {
        if let expectedEpoch, expectedEpoch != epoch { return false }
        if let attemptID, state.processedAttemptIDs.contains(attemptID) { return true }
        return commit { candidate in
        if assisted {
            ReviewQueue.recordAssistedPractice(&candidate, concept: concept, now: now)
        } else {
            ReviewQueue.recordReview(&candidate, concept: concept, rating: .forBand(band),
                                     interval: interval, now: now, scheduler: scheduler,
                                     evLoss: evLoss)
        }
        if let attemptID {
            candidate.processedAttemptIDs.insert(attemptID)
            let key = DailyPracticeKey(day: DayKey(now), concept: concept.rawValue,
                                       mode: mode, formatVersion: 1,
                                       language: language.rawValue, assisted: assisted)
            candidate.recordDetailedAttempt(PracticeEvidence(
                attemptID: attemptID, key: key, at: now, band: band,
                eligibleCorrectSeconds: !assisted && band == .spotOn
                    && (evLoss == nil || evLoss == 0) ? eligibleSeconds : nil,
                decisionLossBB: evLoss))
        }
        }
    }

    /// One decision at the Graded 1:1 table counts toward the day's practice only
    /// (D53): no schedule, accuracy or tier. The same attempt counts once.
    @discardableResult
    func recordTableDecision(attemptID: String, band: GradeBand, language: LearningLanguage,
                             now: Date = Date()) -> Bool {
        guard !state.processedAttemptIDs.contains(attemptID) else { return true }
        return commit { $0.recordTableDecision(attemptID: attemptID, band: band,
                                               language: language.rawValue, now: now) }
    }

    /// Records a fully answered node's result (cleared at the pass mark), then evaluates each concept against only
    /// its own current-session evidence. Missing or extra evidence changes nothing.
    @discardableResult
    func completeNode(_ node: CurriculumNode, scheduled: [Concept],
                      evidence: [Concept: SessionEvidence], now: Date = Date()) -> Bool {
        guard Curriculum.isValidSession(scheduled, for: node),
              SessionEvidence.validates(evidence, scheduled: scheduled)
        else { return false }
        return commit { candidate in
        Self.recordNodeResult(&candidate, node: node, right: evidence.values.reduce(0) { $0 + $1.spotOn },
                              questions: scheduled.count, now: now)

        let viaBoss: Bool
        if case .boss = node.kind { viaBoss = true } else { viaBoss = false }
        for concept in Set(scheduled) {
            guard let conceptEvidence = evidence[concept],
                  conceptEvidence.attempted > 0 else { continue }
            let level = viaBoss ? Curriculum.challengeLevel(of: concept, in: node, state: candidate) : node.level
            candidate.updateRecord(for: concept) {
                Mastery.promote(&$0, evidence: conceptEvidence, viaBoss: viaBoss,
                                level: level, of: concept, now: now)
            }
        }
        }
    }

    /// A finished walkthrough releases the stuck-state guard without fabricating a
    /// graded attempt, review schedule, streak credit, or mastery evidence.
    func completeWalkthrough(concept: Concept) {
        _ = commit { Mastery.completeWalkthrough(&$0, concept: concept) }
    }

    @discardableResult
    func beginFirstLesson(seed: UInt64, expectedEpoch: UUID) -> Bool {
        guard expectedEpoch == epoch, state.pendingFirstLesson == nil else { return false }
        return commit { $0.pendingFirstLesson = FirstLessonSnapshot(variationSeed: seed) }
    }

    @discardableResult
    func saveFirstLesson(_ snapshot: FirstLessonSnapshot, expectedEpoch: UUID) -> Bool {
        guard expectedEpoch == epoch, snapshot.isValid,
              let previous = state.pendingFirstLesson,
              previous.variationSeed == snapshot.variationSeed,
              previous.comparisonVersion == snapshot.comparisonVersion,
              Set(previous.responses.keys).isSubset(of: Set(snapshot.responses.keys)) else {
            return false
        }
        return commit { $0.pendingFirstLesson = snapshot }
    }

    /// Stopping the guide keeps its resumable examples without claiming completion.
    @discardableResult
    func dismissFirstLesson(expectedEpoch: UUID) -> Bool {
        guard expectedEpoch == epoch else { return false }
        return commit { $0.openingDismissed = true }
    }

    var openingContinuesToUnitA: Bool {
        !hasHistoricalActivity && state.basicsLessonCompleted != true
            && state.activeNodeSession == nil && state.activeRound == nil
            && state.activeReviewSession == nil && state.pairLesson == nil
            && state.unitA?.phase != .finished
    }

    /// All five comparisons must have been answered or demonstrated. This writes no
    /// graded answer, review, streak, node, or mastery evidence.
    @discardableResult
    func completeFirstLesson(expectedEpoch: UUID) -> Bool {
        guard expectedEpoch == epoch,
              let snapshot = state.pendingFirstLesson,
              snapshot.isValid, snapshot.hasExploredAllComparisons,
              snapshot.step == .wrapUp else { return false }
        let continuesToUnitA = openingContinuesToUnitA
        return commit {
            $0.firstLessonCompleted = true
            $0.openingDismissed = true
            $0.pendingFirstLesson = nil
            if continuesToUnitA && $0.unitA == nil { $0.unitA = UnitAProgress() }
        }
    }

    @discardableResult
    func beginUnitA(expectedEpoch: UUID, initial: UnitAProgress = UnitAProgress()) -> Bool {
        guard expectedEpoch == epoch, unreadable == nil, saveError == nil else { return false }
        if state.unitA != nil { return true }
        return commit { $0.unitA = initial }
    }

    @discardableResult
    func applyUnitA(_ action: UnitAAction, from previous: UnitAProgress, expectedEpoch: UUID,
                    selecting choice: Int? = nil) -> Bool {
        guard expectedEpoch == epoch, state.unitA == previous else { return false }
        var updated = previous
        if let choice, updated.selection != choice, !updated.apply(.select(choice)) { return false }
        guard updated.apply(action) else { return false }
        return commit {
            $0.unitA = updated
            if action == .advance { $0.unitACardDraft = nil }
        }
    }

    @discardableResult
    func beginUnitB(expectedEpoch: UUID) -> Bool {
        guard expectedEpoch == epoch, unreadable == nil, saveError == nil else { return false }
        if state.unitB != nil { return true }
        return commit { $0.unitB = UnitBProgress() }
    }

    @discardableResult
    func applyUnitB(_ action: UnitBAction, from previous: UnitBProgress, expectedEpoch: UUID) -> Bool {
        guard expectedEpoch == epoch, state.unitB == previous else { return false }
        if case let .completePairLesson(score) = action {
            guard state.pairLesson?.bestFirstRight == score else { return false }
        }
        var updated = previous
        guard updated.apply(action) else { return false }
        return commit { $0.unitB = updated }
    }

    #if DEBUG
    /// Navigate a fresh simulator test store using the same transitions as a learner.
    func beginUnitBDemo(at lesson: UnitBLesson?, expectedEpoch: UUID) -> Bool {
        guard expectedEpoch == epoch else { return false }
        if state.unitB != nil { return true }
        var unit = UnitBProgress()
        var pair = state.pairLesson
        while unit.phase != .finished && unit.lesson != lesson {
            let action: UnitBAction
            if unit.phase == .pairLesson {
                if pair == nil { pair = Self.passedPairLessonDemo() }
                guard let score = pair?.bestFirstRight else { return false }
                action = .completePairLesson(bestFirstRight: score)
            } else if let activity = unit.activity, !unit.revealed {
                switch activity.kind {
                case .example:
                    action = .advance
                case .choice:
                    guard let correct = activity.correctChoice else { return false }
                    action = unit.selection == nil ? .select(correct) : .submit
                case .bestFive:
                    for (index, card) in (activity.learner + activity.board).enumerated()
                        where activity.correctFive.contains(card) {
                        guard unit.apply(.toggleCard(index)) else { return false }
                    }
                    action = .submit
                }
            } else {
                action = .advance
            }
            guard unit.apply(action) else { return false }
        }
        return commit {
            $0.unitB = unit
            $0.pairLesson = pair
        }
    }

    private static func passedPairLessonDemo() -> PairLessonProgress? {
        var pair = PairLessonProgress(seed: 42)
        while pair.phase != .finished {
            let action: PairLessonAction
            if pair.phase == .example || pair.revealed {
                action = .advance
            } else if pair.selection != nil {
                action = .submit
            } else if let question = pair.currentQuestion {
                action = .select(question.winner)
            } else {
                return nil
            }
            guard pair.apply(action) else { return nil }
        }
        return pair
    }
    #endif

    @discardableResult
    func beginTableCourse(_ unit: TableCourseUnit, expectedEpoch: UUID) -> Bool {
        guard expectedEpoch == epoch, unreadable == nil, saveError == nil,
              unit != .milestone || state.progress(in: .chips)?.phase == .finished else { return false }
        if state.progress(in: unit) != nil { return true }
        return commit {
            var units = $0.tableCourse ?? [:]
            units[unit.rawValue] = TableCourseProgress(unit: unit)
            $0.tableCourse = units
        }
    }

    @discardableResult
    func applyTableCourse(_ action: TableCourseAction, from previous: TableCourseProgress,
                          expectedEpoch: UUID) -> Bool {
        guard expectedEpoch == epoch, state.progress(in: previous.unit) == previous else { return false }
        var updated = previous
        guard updated.apply(action) else { return false }
        let now = courseReviewNow
        return commit {
            $0.tableCourse?[updated.unit.rawValue] = updated
            $0.scheduleMasteryReview(for: updated, now: now)
        }
    }

    #if DEBUG
    func beginTableCourseDemo(_ lesson: TableCourseLesson, expectedEpoch: UUID) -> Bool {
        guard expectedEpoch == epoch else { return false }
        if state.progress(in: lesson.unit) != nil { return true }
        guard let sample = Self.tableCourseSample(lesson.unit, stopAt: lesson) else { return false }
        let chipPrerequisite = lesson.unit == .milestone && state.progress(in: .chips) == nil
            ? Self.tableCourseSample(.chips, stopAt: nil) : nil
        return commit {
            var units = $0.tableCourse ?? [:]
            if let chipPrerequisite { units[TableCourseUnit.chips.rawValue] = chipPrerequisite }
            units[lesson.unit.rawValue] = sample
            $0.tableCourse = units
        }
    }

    /// Finishes every path unit before `unit`, or the whole path when `unit` is nil.
    func completeEarlierCoreDemo(before unit: TableCourseUnit?, expectedEpoch: UUID) -> Bool {
        let path = TableCourseUnit.corePath + TableCourseUnit.completionPractice
        guard expectedEpoch == epoch,
              let index = unit.map({ path.firstIndex(of: $0) }) ?? path.count else { return false }
        var earlier: [String: TableCourseProgress] = state.tableCourse ?? [:]
        for prior in path.prefix(index) where earlier[prior.rawValue] == nil {
            guard let sample = Self.tableCourseSample(prior, stopAt: nil) else { return false }
            earlier[prior.rawValue] = sample
        }
        return earlier.isEmpty || commit { $0.tableCourse = earlier }
    }

    /// Finishes one unit, so its lessons count as studied (the replay bridge's demo).
    func finishTableUnitDemo(_ unit: TableCourseUnit, expectedEpoch: UUID) -> Bool {
        guard expectedEpoch == epoch, state.progress(in: unit)?.phase != .finished,
              let sample = Self.tableCourseSample(unit, stopAt: nil) else { return false }
        return commit {
            var units = $0.tableCourse ?? [:]
            units[unit.rawValue] = sample
            $0.tableCourse = units
        }
    }

    private static func tableCourseSample(_ unit: TableCourseUnit, stopAt lesson: TableCourseLesson?)
        -> TableCourseProgress? {
        var sample = TableCourseProgress(unit: unit)
        while sample.phase != .finished && sample.lesson != lesson {
            let action: TableCourseAction
            if let activity = sample.activity, !activity.isExample, !sample.revealed {
                guard let answer = activity.correctChoice else { return nil }
                action = sample.selection == nil ? .select(answer) : .submit
            } else {
                action = .advance
            }
            guard sample.apply(action) else { return nil }
        }
        return sample
    }
    #endif

    @discardableResult
    func beginCourseReview(_ scope: CourseReviewScope, expectedEpoch: UUID,
                           replacingFinished: Bool = false,
                           returnPoint: ReplayReturnPoint? = nil,
                           seed: UInt64 = UInt64.random(in: UInt64.min...UInt64.max)) -> Bool {
        guard expectedEpoch == epoch, unreadable == nil, saveError == nil else { return false }
        if let returnPoint {
            guard case .replay(let skill) = scope, canStartReplayQuestion(skill, at: returnPoint),
                  state.quickPlaySessions.contains(where: {
                      $0.id == returnPoint.sessionID && $0.hands.contains { $0.handID == returnPoint.handID }
                  }) else { return false }
        }
        // Results waiting close when another review starts: their answers are already
        // in the review history, and only one review is saved at a time. Results from
        // before schema 20 are not in history, so they wait for Done instead.
        var base = state
        let closing = state.courseReview
        if let closing {
            let wantsNewQuestions = replacingFinished || returnPoint != nil
            if closing.scope == scope && (closing.phase != .finished || !wantsNewQuestions) {
                return true
            }
            guard closing.phase == .finished, closing.seed != state.reviewOpenAtUpgrade else { return false }
            base.finishMasteryReview(closing)
        }
        let eligible = CourseReviewSession.eligibleSkills(in: base, scope: scope, today: courseReviewDay)
        guard let review = CourseReviewSession(scope: scope, eligibleSkills: eligible, seed: seed) else {
            return false
        }
        return commit(startsDetailedTracking: false) {
            if let closing {
                $0.finishMasteryReview(closing)
                $0.courseReviewCardDraft = nil
            }
            $0.courseReview = review
            if let returnPoint { $0.replayReturn = returnPoint }
        }
    }

    func canStartReplayQuestion(_ skill: CourseReviewSkill, at point: ReplayReturnPoint) -> Bool {
        if let other = state.activeReviewSession, other.phase != .finished { return false }
        let scope = CourseReviewScope.replay(skill)
        if let review = state.courseReview {
            if review.phase != .finished { return review.scope == scope && state.replayReturn == point }
            if review.seed == state.reviewOpenAtUpgrade { return false }
        }
        return !CourseReviewSession.eligibleSkills(in: state, scope: scope, today: courseReviewDay).isEmpty
    }

    @discardableResult
    func applyCourseReview(_ action: CourseReviewAction, from previous: CourseReviewSession,
                           expectedEpoch: UUID, selecting choice: Int? = nil) -> Bool {
        guard expectedEpoch == epoch, state.courseReview == previous else { return false }
        var updated = previous
        if let choice, updated.selection != choice, !updated.apply(.select(choice)) { return false }
        guard updated.apply(action) else { return false }
        let day = courseReviewDay
        return commit(startsDetailedTracking: false) {
            $0.courseReview = updated
            $0.recordReviewAnswer(from: previous, to: updated, day: day)
            if action == .advance { $0.courseReviewCardDraft = nil }
        }
    }

    @discardableResult
    func checkCourseReviewCorrection(from session: CourseReviewSession, expectedEpoch: UUID) -> Bool {
        guard expectedEpoch == epoch, state.courseReview == session, session.answeredCorrectly == false,
              let activity = session.activity, let pick = activity.pick,
              let draft = state.courseReviewCardDraft, draft.activityID == activity.id,
              draft.correctionPhase == .picking else { return false }
        var attempt = CardOwnershipAttempt(pick: pick, restoring: false, draft: draft)
        guard let correct = attempt.check() else { return false }
        let day = courseReviewDay
        return commit(startsDetailedTracking: false) {
            $0.courseReviewCardDraft = CardOwnershipDraft(activityID: activity.id, correction: attempt)
            $0.recordCheckedReviewCorrection(in: session, correct: correct, day: day)
        }
    }

    @discardableResult
    func saveCardOwnershipDraft(_ draft: CardOwnershipDraft?,
                                at path: WritableKeyPath<ProgressState, CardOwnershipDraft?>,
                                expectedEpoch: UUID) -> Bool {
        guard expectedEpoch == epoch else { return false }
        if state[keyPath: path] == draft { return true }
        return commit(startsDetailedTracking: false) { $0[keyPath: path] = draft }
    }

    @discardableResult
    func closeFinishedCourseReview(from previous: CourseReviewSession, expectedEpoch: UUID) -> Bool {
        guard expectedEpoch == epoch, state.courseReview == previous,
              previous.phase == .finished else { return false }
        return commit(startsDetailedTracking: false) {
            $0.finishMasteryReview(previous)
            $0.courseReview = nil
            $0.courseReviewCardDraft = nil
            if $0.reviewOpenAtUpgrade == previous.seed { $0.reviewOpenAtUpgrade = nil }
        }
    }

    /// Learn leads with the basics lesson only for someone who has not started the
    /// course: nothing cleared, no starting-point recommendation, lesson unfinished.
    var shouldSuggestBasicsLesson: Bool { Curriculum.suggestsBasicsLesson(in: state) }

    /// The one row Learn marks.
    var markedLesson: MarkedLesson? { Curriculum.markedLesson(in: state) }

    /// The app's single answer to "what next?". Learn and Progress both read this.
    func nextStep(for path: LearnPath) -> LearnNextStep {
        LearnNextStep(state: state, courseDay: courseReviewDay,
                      pairDay: PairLessonFollowUpProgress.localDay(at: pairLessonNow),
                      legacyDue: dueConcepts().count, path: path)
    }

    /// Saves the replay frame an optional practice question leaves from.
    @discardableResult
    func saveReplayReturn(_ point: ReplayReturnPoint?, expectedEpoch: UUID) -> Bool {
        guard expectedEpoch == epoch else { return false }
        if state.replayReturn == point { return true }
        return commit(startsDetailedTracking: false) { $0.replayReturn = point }
    }

    /// Like the first lesson, the basics lesson is practice: finishing it writes only
    /// its marker.
    func completeBasicsLesson() {
        _ = commit { $0.basicsLessonCompleted = true }
    }

    private var courseReviewNow: Date {
        let now = Date()
        #if DEBUG
        let env = ProcessInfo.processInfo.environment
        if env["GT_TEST_STORE_ID"].flatMap(UUID.init(uuidString:)) != nil,
           env["GT_TEST_COURSE_DAY_OFFSET"] == "1" {
            return Calendar.current.date(byAdding: .day, value: 1, to: now) ?? now
        }
        #endif
        return now
    }

    func hasSolvedDailyHand(on day: DayKey) -> Bool { state.solvedDailyHand(on: day) }

    /// Records the day only (D78). The answer is not graded into skills, mastery or review.
    @discardableResult
    func completeDailyHand(day: DayKey, expectedEpoch: UUID) -> Bool {
        guard expectedEpoch == epoch else { return false }
        if state.solvedDailyHand(on: day) { return true }
        return commit(startsDetailedTracking: false) { $0.markDailyHandSolved(day) }
    }

    var courseReviewDay: DayKey {
        PairLessonFollowUpProgress.localDay(at: courseReviewNow)
    }

    // MARK: - One-pair lesson

    @discardableResult
    func beginPairLesson(seed: UInt64 = UInt64.random(in: UInt64.min...UInt64.max),
                         expectedEpoch: UUID) -> Bool {
        guard expectedEpoch == epoch, unreadable == nil, saveError == nil else { return false }
        if state.pairLesson != nil { return true }
        let sawCompletedGuide = state.firstLessonCompleted == true && state.openingDismissed == true
        let sawHigherPair = FirstLesson.Rule.allCases.firstIndex(of: .higherPair).map { index in
            state.pendingFirstLesson?.responses[index] != nil
        } ?? false
        let lesson = PairLessonProgress(seed: seed, exampleAlreadySeen: sawCompletedGuide || sawHigherPair)
        return commit { $0.pairLesson = lesson }
    }

    /// Use the same clock for scheduling and checking availability.
    var pairLessonNow: Date {
        let now = Date()
        #if DEBUG
        let environment = ProcessInfo.processInfo.environment
        if environment["GT_TEST_STORE_ID"].flatMap(UUID.init(uuidString:)) != nil,
           environment["GT_TEST_PAIR_DAY_OFFSET"] == "1" {
            return Calendar.current.date(byAdding: .day, value: 1, to: now) ?? now
        }
        #endif
        return now
    }

    @discardableResult
    func applyPairLesson(_ action: PairLessonAction, from previous: PairLessonProgress,
                         expectedEpoch: UUID, now: Date? = nil) -> Bool {
        guard expectedEpoch == epoch, state.pairLesson == previous else { return false }
        var updated = previous
        guard updated.apply(action) else { return false }
        return commit {
            $0.pairLesson = updated
            if updated.phase == .finished {
                $0.pairLessonFollowUp = .recordingCompletion(
                    of: updated, previous: $0.pairLessonFollowUp, at: now ?? pairLessonNow)
                if updated.passed, let score = updated.bestFirstRight, var unit = $0.unitB,
                   unit.apply(.completePairLesson(bestFirstRight: score)) {
                    $0.unitB = unit
                }
            }
        }
    }

    @discardableResult
    func applyPairLessonFollowUp(_ action: PairLessonAction, to kind: PairLessonFollowUpKind,
                                 from previous: PairLessonFollowUpProgress, expectedEpoch: UUID,
                                 now: Date? = nil) -> Bool {
        guard expectedEpoch == epoch, state.pairLessonFollowUp == previous else { return false }
        var updated = previous
        let today = PairLessonFollowUpProgress.localDay(at: now ?? pairLessonNow)
        guard updated.apply(action, to: kind, today: today) else { return false }
        return commit {
            $0.recordPairFollowUp(kind, from: previous, to: updated, day: today)
            $0.pairLessonFollowUp = updated
        }
    }

    @discardableResult
    func restartPairLesson(from previous: PairLessonProgress,
                           seed: UInt64 = UInt64.random(in: UInt64.min...UInt64.max),
                           expectedEpoch: UUID) -> Bool {
        guard expectedEpoch == epoch, state.pairLesson == previous else { return false }
        var updated = previous
        guard updated.restart(seed: seed) else { return false }
        return commit {
            $0.keepCompletedPairAnswers(previous)
            $0.pairLesson = updated
        }
    }

    // MARK: - beginner sessions and durable summaries

    /// A new round never replaces an unfinished round by accident.
    @discardableResult
    func beginRound(concept: Concept, seed: UInt64, roundID: String = UUID().uuidString,
                    expectedEpoch: UUID) -> Bool {
        guard expectedEpoch == epoch, state.activeRound == nil else { return false }
        let needsIntro = state.record(for: concept).total == 0
            && !state.introducedConcepts.contains(concept.rawValue)
        // Practice deals the highest step passed (D53); the first step keeps format 1.
        let level = Curriculum.passedLevel(of: concept, in: state)
        return commit { candidate in
            var round = PracticeRound(id: roundID, concept: concept.rawValue, seed: seed,
                formatVersion: level > .learn ? 2 : 1, introPhase: needsIntro ? .show : nil)
            if level > .learn { round.level = level.rawValue }
            candidate.activeRound = round
        }
    }

    @discardableResult
    func advanceRoundIntroduction(roundID: String, skip: Bool,
                                  expectedEpoch: UUID) -> Bool {
        guard expectedEpoch == epoch, let round = state.activeRound,
              round.id == roundID, let phase = round.introPhase else { return false }
        return commit { candidate in
            if phase == .show && !skip {
                candidate.activeRound?.introPhase = .together
            } else {
                candidate.activeRound?.introPhase = nil
                candidate.activeRound?.guidedDraft = nil
                candidate.activeRound?.guidedAnswer = nil
                candidate.introducedConcepts.insert(round.concept)
            }
        }
    }

    @discardableResult
    func setRoundShowBeat(roundID: String, index: Int, expectedEpoch: UUID) -> Bool {
        guard expectedEpoch == epoch, let round = state.activeRound,
              round.id == roundID, round.introPhase == .show,
              (0...100).contains(index) else { return false }
        if round.showBeatIndex == index { return true }
        return commit { $0.activeRound?.showBeatIndex = index }
    }

    @discardableResult
    func saveRoundGuidedDraft(roundID: String, input: SavedDrillDraftInput,
                              expectedEpoch: UUID) -> Bool {
        guard expectedEpoch == epoch, let round = state.activeRound,
              round.id == roundID, round.introPhase == .together,
              round.guidedAnswer == nil,
              let concept = Concept(rawValue: round.concept), input.isValid(for: concept)
        else { return false }
        let draft = SavedDrillDraft(ordinal: 0, concept: round.concept, input: input)
        if round.guidedDraft == draft { return true }
        return commit { $0.activeRound?.guidedDraft = draft }
    }

    @discardableResult
    func commitRoundGuidedAnswer(roundID: String, band: GradeBand,
                                 input: Data, reveal: Data,
                                 expectedEpoch: UUID) -> Bool {
        guard expectedEpoch == epoch, let round = state.activeRound,
              round.id == roundID, round.introPhase == .together,
              !input.isEmpty, !reveal.isEmpty else { return false }
        if round.guidedAnswer != nil { return true }
        return commit { candidate in
            candidate.activeRound?.guidedAnswer = RoundAnswer(
                attemptID: "guided:\(round.id)", ordinal: 0, band: band,
                submittedAt: Date(), input: input, reveal: reveal)
            candidate.activeRound?.guidedDraft = nil
        }
    }

    @discardableResult
    func saveRoundDraft(roundID: String, ordinal: Int, input: SavedDrillDraftInput,
                        expectedEpoch: UUID) -> Bool {
        saveGradedDraft(\.activeRound, id: roundID, ordinal: ordinal, input: input,
                        expectedEpoch: expectedEpoch)
    }

    @discardableResult
    func commitRoundAnswer(roundID: String, attemptID: String, ordinal: Int,
                           band: GradeBand, language: String, assisted: Bool,
                           formatVersion: Int? = nil, input: Data, reveal: Data,
                           eligibleSeconds: Double? = nil, interval: IntervalAnswer? = nil,
                           evLoss: Double? = nil, now: Date = Date(),
                           expectedEpoch: UUID) -> Bool {
        guard ["ko", "en"].contains(language),
              evLoss.map({ $0.isFinite && $0 >= 0 }) ?? true else { return false }
        return commitGradedAnswer(
            \.activeRound, id: roundID, attemptID: attemptID, ordinal: ordinal, band: band,
            mode: "single-skill", language: language, assisted: assisted, input: input,
            reveal: reveal, eligibleSeconds: eligibleSeconds, interval: interval,
            evLoss: evLoss, now: now, expectedEpoch: expectedEpoch,
            fits: { round in round.introPhase == nil
                && formatVersion.map { $0 == round.formatVersion } ?? true })
    }

    @discardableResult
    func nextRoundQuestion(roundID: String, afterOrdinal: Int,
                           expectedEpoch: UUID) -> Bool {
        nextGradedQuestion(\.activeRound, id: roundID, afterOrdinal: afterOrdinal,
                           expectedEpoch: expectedEpoch)
    }

    @discardableResult
    func dismissFinishedRound(roundID: String, expectedEpoch: UUID) -> Bool {
        guard expectedEpoch == epoch, let round = state.activeRound,
              round.id == roundID, round.phase == .finished else { return false }
        return commit { $0.activeRound = nil }
    }

    @discardableResult
    func beginReviewSession(now: Date = Date(), seed: UInt64, expectedEpoch: UUID) -> Bool {
        guard expectedEpoch == epoch else { return false }
        if state.activeReviewSession != nil { return true }
        let concepts = ReviewQueue.sessionConcepts(in: state, at: now)
        guard !concepts.isEmpty else { return false }
        let levels = concepts.map { Curriculum.passedLevel(of: $0, in: state).rawValue }
        return commit { candidate in
            var session = ReviewSessionSnapshot(
                id: UUID().uuidString, seed: seed,
                scheduledConcepts: concepts.map(\.rawValue))
            // Each skill at the learner's step (D53); none stored while all are first steps.
            if levels.contains(where: { $0 > DrillLevel.learn.rawValue }) { session.levels = levels }
            candidate.activeReviewSession = session
        }
    }

    @discardableResult
    func saveReviewDraft(sessionID: String, ordinal: Int, input: SavedDrillDraftInput,
                         expectedEpoch: UUID) -> Bool {
        saveGradedDraft(\.activeReviewSession, id: sessionID, ordinal: ordinal, input: input,
                        expectedEpoch: expectedEpoch)
    }

    @discardableResult
    func commitReviewAnswer(sessionID: String, attemptID: String, ordinal: Int,
                            band: GradeBand, input: Data, reveal: Data,
                            language: LearningLanguage, assisted: Bool = false,
                            interval: IntervalAnswer? = nil,
                            evLoss: Double? = nil, eligibleSeconds: Double? = nil,
                            now: Date = Date(), expectedEpoch: UUID) -> Bool {
        // Help leaves the concept unscheduled, so it stays due and returns later.
        commitGradedAnswer(
            \.activeReviewSession, id: sessionID, attemptID: attemptID, ordinal: ordinal,
            band: band, mode: "review", language: language.rawValue, assisted: assisted,
            input: input, reveal: reveal, eligibleSeconds: eligibleSeconds, interval: interval,
            evLoss: evLoss, now: now, expectedEpoch: expectedEpoch)
    }

    @discardableResult
    func nextReviewQuestion(sessionID: String, afterOrdinal: Int,
                            expectedEpoch: UUID) -> Bool {
        nextGradedQuestion(\.activeReviewSession, id: sessionID, afterOrdinal: afterOrdinal,
                           expectedEpoch: expectedEpoch)
    }

    @discardableResult
    func dismissFinishedReviewSession(sessionID: String, expectedEpoch: UUID) -> Bool {
        guard expectedEpoch == epoch, state.activeReviewSession?.id == sessionID,
              state.activeReviewSession?.phase == .finished else { return false }
        return commit { $0.activeReviewSession = nil }
    }

    /// Only an explicit concept change discards the unfinished question sequence;
    /// each already committed answer remains in the concepts and daily history.
    @discardableResult
    func abandonRound(roundID: String, expectedEpoch: UUID) -> Bool {
        guard expectedEpoch == epoch, state.activeRound?.id == roundID else { return false }
        return commit { $0.activeRound = nil }
    }

    @discardableResult
    func beginNodeSession(_ node: CurriculumNode, seed: UInt64,
                          expectedEpoch: UUID) -> Bool {
        guard expectedEpoch == epoch else { return false }
        if state.activeNodeSession?.nodeID == node.id { return true }
        // A finished session has nothing left to play; its answers are already saved.
        guard state.activeNodeSession.map({ $0.phase == .finished }) ?? true else { return false }
        let scheduled = Curriculum.sessionConcepts(for: node, seed: seed)
        guard Curriculum.isValidSession(scheduled, for: node) else { return false }
        let taught = Curriculum.taughtConcept(of: node)
        // A later step goes straight to its questions: its skill was taught at the first.
        let hasSeen = node.level > .learn || taught.map { state.record(for: $0).total > 0
            || state.introducedConcepts.contains($0.rawValue) } ?? true
        // A challenge deals each skill at the learner's step, within its lap (D53).
        var levels: [Int]?
        if case .boss = node.kind {
            let dealt = scheduled.map { Curriculum.challengeLevel(of: $0, in: node, state: state).rawValue }
            if dealt.contains(where: { $0 > DrillLevel.learn.rawValue }) { levels = dealt }
        }
        return commit { candidate in
            candidate.activeNodeSession = NodeSessionSnapshot(
                id: UUID().uuidString, nodeID: node.id, seed: seed,
                scheduledConcepts: scheduled.map(\.rawValue),
                phase: hasSeen ? .question : .show,
                formatVersion: Curriculum.sessionFormat)
            candidate.activeNodeSession?.levels = levels
            // Learn keeps marking this lesson after its session closes (D52).
            candidate.lastNodeID = node.id
            // After two rough lessons the hint is back on the first question, even
            // for a lesson the learner has seen before.
            if hasSeen, taught != nil, state.guidanceIsUp {
                candidate.activeNodeSession?.helpOrdinal = 0
            }
        }
    }

    @discardableResult
    func saveNodeDraft(sessionID: String, ordinal: Int, input: SavedDrillDraftInput,
                       expectedEpoch: UUID) -> Bool {
        saveGradedDraft(\.activeNodeSession, id: sessionID, ordinal: ordinal, input: input,
                        expectedEpoch: expectedEpoch)
    }

    @discardableResult
    func advanceNodeTeaching(sessionID: String, skip: Bool,
                             expectedEpoch: UUID) -> Bool {
        guard expectedEpoch == epoch, let session = state.activeNodeSession,
              session.id == sessionID,
              session.phase == .show || session.phase == .together else { return false }
        return commit { candidate in
            candidate.activeNodeSession?.phase = skip || session.phase == .together
                ? .question : .together
            if candidate.activeNodeSession?.phase == .question {
                candidate.activeNodeSession?.guidedDraft = nil
                candidate.activeNodeSession?.guidedAnswer = nil
                // A learner who stayed for the guided question gets one more with help
                // before answering alone. It is saved as practice with help. Someone
                // who plays sometimes answers alone unless recent lessons went badly.
                if session.formatVersion >= 2, state.guidanceIsUp
                    || (session.phase == .together && state.helpsFirstQuestion) {
                    candidate.activeNodeSession?.helpOrdinal = 0
                }
            }
            if candidate.activeNodeSession?.phase == .question,
               let node = Curriculum.node(id: session.nodeID),
               let taught = Curriculum.taughtConcept(of: node) {
                candidate.introducedConcepts.insert(taught.rawValue)
            }
        }
    }

    @discardableResult
    func setNodeShowBeat(sessionID: String, index: Int, expectedEpoch: UUID) -> Bool {
        guard expectedEpoch == epoch, let session = state.activeNodeSession,
              session.id == sessionID, session.phase == .show,
              (0...100).contains(index) else { return false }
        if session.showBeatIndex == index { return true }
        return commit { $0.activeNodeSession?.showBeatIndex = index }
    }

    @discardableResult
    func saveNodeGuidedDraft(sessionID: String, input: SavedDrillDraftInput,
                             expectedEpoch: UUID) -> Bool {
        guard expectedEpoch == epoch, let session = state.activeNodeSession,
              session.id == sessionID, session.phase == .together,
              session.guidedAnswer == nil,
              let node = Curriculum.node(id: session.nodeID),
              let concept = Curriculum.taughtConcept(of: node)
                ?? Curriculum.concepts(of: node).first,
              input.isValid(for: concept) else { return false }
        let draft = SavedDrillDraft(ordinal: 0, concept: concept.rawValue, input: input)
        if session.guidedDraft == draft { return true }
        return commit { $0.activeNodeSession?.guidedDraft = draft }
    }

    @discardableResult
    func commitNodeGuidedAnswer(sessionID: String, band: GradeBand,
                                input: Data, reveal: Data,
                                expectedEpoch: UUID) -> Bool {
        guard expectedEpoch == epoch, let session = state.activeNodeSession,
              session.id == sessionID, session.phase == .together,
              !input.isEmpty, !reveal.isEmpty else { return false }
        if session.guidedAnswer != nil { return true }
        return commit { candidate in
            candidate.activeNodeSession?.guidedAnswer = RoundAnswer(
                attemptID: "guided:\(session.id)", ordinal: 0, band: band,
                submittedAt: Date(), input: input, reveal: reveal)
            candidate.activeNodeSession?.guidedDraft = nil
        }
    }

    @discardableResult
    func commitNodeAnswer(sessionID: String, attemptID: String, ordinal: Int,
                          band: GradeBand, input: Data, reveal: Data,
                          language: LearningLanguage, assisted: Bool = false,
                          eligibleSeconds: Double? = nil,
                          interval: IntervalAnswer? = nil, evLoss: Double? = nil,
                          now: Date = Date(), expectedEpoch: UUID) -> Bool {
        commitGradedAnswer(
            \.activeNodeSession, id: sessionID, attemptID: attemptID, ordinal: ordinal,
            band: band, mode: "path", language: language.rawValue, assisted: assisted,
            input: input, reveal: reveal, eligibleSeconds: eligibleSeconds, interval: interval,
            evLoss: evLoss, now: now, expectedEpoch: expectedEpoch,
            fits: { Curriculum.node(id: $0.nodeID) != nil }
        ) { candidate, session in
            if ordinal + 1 == session.scheduledConcepts.count,
               let node = Curriculum.node(id: session.nodeID) {
                let answers = candidate.activeNodeSession?.answers.map(\.answer) ?? []
                candidate.recordLessonResult(
                    questions: answers.count,
                    missed: answers.filter { !$0.isAssisted && $0.countedBand != .spotOn }.count,
                    helped: answers.filter(\.isAssisted).count)
                let scheduled = session.scheduledConcepts.compactMap(Concept.init(rawValue:))
                var evidence: [Concept: SessionEvidence] = [:]
                // The lowest step a skill's answers were dealt at is the step they show.
                var levels: [Concept: DrillLevel] = [:]
                for (index, graded) in (candidate.activeNodeSession?.answers ?? []).enumerated() {
                    guard let gradedConcept = Concept(rawValue: graded.concept) else { continue }
                    evidence[gradedConcept, default: SessionEvidence()].record(
                        spotOn: graded.answer.countedBand == .spotOn,
                        assisted: graded.answer.isAssisted)
                    levels[gradedConcept] = min(levels[gradedConcept] ?? .sharp, session.level(at: index))
                }
                if Curriculum.isValidSession(scheduled, for: node, format: session.formatVersion),
                   SessionEvidence.validates(evidence, scheduled: scheduled) {
                    Self.recordNodeResult(&candidate, node: node,
                        right: answers.filter { !$0.isAssisted && $0.countedBand == .spotOn }.count,
                        questions: answers.count, now: now)
                    let viaBoss: Bool
                    if case .boss = node.kind { viaBoss = true } else { viaBoss = false }
                    for (gradedConcept, result) in evidence where result.attempted > 0 {
                        candidate.updateRecord(for: gradedConcept) {
                            Mastery.promote(&$0, evidence: result, viaBoss: viaBoss,
                                            level: levels[gradedConcept] ?? .learn,
                                            of: gradedConcept, now: now)
                        }
                    }
                }
            }
        }
    }

    /// A finished session counts as an attempt and may set a new best score. Only
    /// reaching the pass mark clears the node, and a clear is never taken back.
    private static func recordNodeResult(_ state: inout ProgressState, node: CurriculumNode,
                                         right: Int, questions: Int, now: Date) {
        var record = state.nodes[node.id] ?? NodeRecord()
        record.attempts += 1
        record.recordScore(LessonScore(right: right, questions: questions))
        if PassMark.passes(right: right, questions: questions) {
            record.cleared = true
            if record.clearedAt == nil { record.clearedAt = now }
        }
        state.nodes[node.id] = record
    }

    @discardableResult
    func nextNodeQuestion(sessionID: String, afterOrdinal: Int,
                          expectedEpoch: UUID) -> Bool {
        nextGradedQuestion(\.activeNodeSession, id: sessionID, afterOrdinal: afterOrdinal,
                           expectedEpoch: expectedEpoch)
    }

    @discardableResult
    func dismissFinishedNodeSession(sessionID: String, expectedEpoch: UUID) -> Bool {
        guard expectedEpoch == epoch, let session = state.activeNodeSession,
              session.id == sessionID, session.phase == .finished else { return false }
        return commit { $0.activeNodeSession = nil }
    }

    /// Explicitly changing lessons retains all committed answers and their schedule.
    @discardableResult
    func abandonNodeSession(expectedEpoch: UUID) -> Bool {
        guard expectedEpoch == epoch, state.activeNodeSession != nil else { return false }
        return commit { $0.activeNodeSession = nil }
    }

    @discardableResult
    func markIntroductionSeen(_ concept: Concept, expectedEpoch: UUID) -> Bool {
        guard expectedEpoch == epoch else { return false }
        if state.introducedConcepts.contains(concept.rawValue) { return true }
        return commit { $0.introducedConcepts.insert(concept.rawValue) }
    }

    @discardableResult
    func setPlacement(report: PlacementSelfReport?, answers: [String: String],
                      skipped: Bool, expectedEpoch: UUID, now: Date = Date()) -> Bool {
        guard expectedEpoch == epoch,
              answers.keys.allSatisfy({ PlacementGuide.questionIDs.contains($0) })
        else { return false }
        let recommendation = skipped ? nil : PlacementGuide.recommendation(
            report: report, answers: answers).rawValue
        return commit { candidate in
            candidate.placement = PlacementState(selfReport: report, answers: answers,
                                                 recommendedConcept: recommendation,
                                                 completedAt: now, skipped: skipped)
        }
    }

    // MARK: - four-seat practice

    @discardableResult
    func startTable(seed: UInt64, styles: [Archetype], startingStack: Int? = nil, handLimit: Int? = nil,
                    hidingStyles: Bool = false,
                    replacing handID: String? = nil, expectedEpoch: UUID, now: Date = Date()) throws -> Bool {
        let previous = state.tableState
        guard expectedEpoch == epoch, previous?.handID == handID, (1...3).contains(styles.count) else {
            return false
        }
        var table = PracticeTableState(seed: seed, styles: styles, handID: UUID().uuidString,
                                       startingStack: startingStack, handLimit: handLimit, knockouts: handLimit != nil,
                                       hidingStyles: hidingStyles)
        try table.advanceBots()
        let observation = observationIfSettled(table, now: now)
        return commit(keepFailedCandidate: false) { candidate in
            if let previous {
                candidate.finishQuickPlay(previous)
                candidate.freePlayQuest = nil
            }
            candidate.tableState = table
            candidate.saveQuickPlaySnapshot(table)
            if let observation { candidate.appendHandObservation(observation) }
        }
    }

    /// Whether a computer's style must stay unnamed on screen. A hand from the live game
    /// follows the live table's reveals; a game that has ended shows every style.
    func isStyleHidden(seat: Int, in hand: PracticeTableState) -> Bool {
        guard hand.hidesStyles, let live = state.tableState, !live.isGameOver,
              live.seed == hand.seed, live.styles == hand.styles else { return false }
        return live.isStyleHidden(seat: seat)
    }

    /// Tapping a hidden seat shows its style for the rest of the game (D75). The saved
    /// table and its archive snapshot change together, so they stay equal.
    @discardableResult
    func revealTableStyle(seat: Int, handID: String, expectedEpoch: UUID) -> Bool {
        guard expectedEpoch == epoch, var table = state.tableState, table.handID == handID,
              table.hidesStyles, (try? table.revealStyle(seat: seat)) != nil else { return false }
        if table.revealedSeats == state.tableState?.revealedSeats { return true }
        return commit(startsDetailedTracking: false) { candidate in
            candidate.tableState = table
            candidate.refreshQuickPlaySnapshot(table)
        }
    }

    /// Bots and settlement are reduced before the one atomic write. A duplicate
    /// action ID reads the saved table and never adds a second observation.
    @discardableResult
    func applyTableAction(_ action: PracticeAction, actionID: String,
                          handID: String, now: Date = Date(),
                          expectedEpoch: UUID) throws -> Bool {
        guard expectedEpoch == epoch, !actionID.isEmpty,
              var table = state.tableState, table.handID == handID else { return false }
        if table.appliedActionIDs.contains(actionID) { return true }
        guard table.currentSeat == 0 else { throw PracticeTableError.wrongSeat }
        try table.apply(action, actionID: actionID)
        try table.advanceBots()
        let observation = observationIfSettled(table, now: now)
        return commit { candidate in
            candidate.tableState = table
            candidate.saveQuickPlaySnapshot(table)
            if let observation { candidate.appendHandObservation(observation) }
        }
    }

    @discardableResult
    func nextTableHand(handID: String, after previousHandID: String,
                       expectedEpoch: UUID, now: Date = Date()) throws -> Bool {
        guard expectedEpoch == epoch, !handID.isEmpty,
              var table = state.tableState else { return false }
        if table.handID == handID { return true }
        guard table.handID == previousHandID else { return false }
        let previous = table
        try table.nextHand(handID: handID)
        try table.advanceBots()
        let observation = observationIfSettled(table, now: now)
        return commit { candidate in
            candidate.captureQuickPlay(previous)
            candidate.tableState = table
            candidate.freePlayQuest?.beginNextHand()
            candidate.saveQuickPlaySnapshot(table)
            if let observation { candidate.appendHandObservation(observation) }
        }
    }

    @discardableResult
    func joinFreePlayQuest(handID: String, expectedEpoch: UUID) -> Bool {
        guard expectedEpoch == epoch, let table = state.tableState, table.handID == handID else { return false }
        if state.freePlayQuest != nil { return true }
        var quest = FreePlayQuest()
        // A result already on screen may have shown its rank before the player joined.
        quest.resolve(nil, table: table)
        return commit(startsDetailedTracking: false) { $0.freePlayQuest = quest }
    }

    @discardableResult
    func resolveFreePlayQuest(_ category: Int?, handID: String, expectedEpoch: UUID) -> Bool {
        guard expectedEpoch == epoch, let table = state.tableState, table.handID == handID,
              var quest = state.freePlayQuest else { return false }
        if let response = quest.response {
            return response.handID == handID && response.category == category
        }
        guard quest.resolve(category, table: table) else { return false }
        return commit(startsDetailedTracking: false) { $0.freePlayQuest = quest }
    }

    func freePlayQuestAwaitsAnswer(handID: String) -> Bool {
        guard let table = state.tableState, table.handID == handID, let quest = state.freePlayQuest,
              !quest.isComplete, quest.response == nil else { return false }
        return FreePlayQuestQuestion(table) != nil
    }

    func prepareFreePlayReview(handID: String, expectedEpoch: UUID) -> Bool {
        guard expectedEpoch == epoch else { return false }
        guard freePlayQuestAwaitsAnswer(handID: handID) else { return true }
        guard let table = state.tableState, var quest = state.freePlayQuest,
              quest.resolve(nil, table: table) else { return false }
        // The view may retry this request while it still owns the review route.
        return commit(startsDetailedTracking: false, keepFailedCandidate: false) { $0.freePlayQuest = quest }
    }

    /// Explicit ending discards an unfinished hand and retains settled archive evidence.
    @discardableResult
    func endTable(handID: String, expectedEpoch: UUID) -> Bool {
        guard expectedEpoch == epoch, let table = state.tableState,
              table.handID == handID else { return false }
        return commit {
            $0.finishQuickPlay(table)
            $0.tableState = nil
            $0.freePlayQuest = nil
        }
    }

    @discardableResult
    func leaveFinishedTable(handID: String, expectedEpoch: UUID) -> Bool {
        guard state.tableState?.street == .finished else { return false }
        return endTable(handID: handID, expectedEpoch: expectedEpoch)
    }

    func observedStyle(asOf now: Date = Date()) -> PracticeStyleReport {
        PracticeStyleAnalysis.report(state.recentHands, asOf: DayKey(now).raw)
    }

    private func observationIfSettled(_ table: PracticeTableState,
                                      now: Date) -> PracticeHandObservation? {
        guard let review = table.review else { return nil }
        return PracticeHandObservation(handID: review.handID, day: DayKey(now).raw,
                                       rulesVersion: table.storedRulesVersion, policyVersion: table.storedPolicyVersion,
                                       voluntarilyEntered: review.learnerEnteredVoluntarily,
                                       raisedPreflop: review.learnerRaisedPreflop)
    }

    // MARK: - recovery (spec §8.2)

    func exportData() throws -> Data {
        if unreadable != nil { return try store.exportData() }
        return try store.exportData(pendingState ?? state)
    }

    func importData(_ data: Data) throws {
        try replace(with: store.importData(data))
    }

    func importPrepared(_ prepared: PreparedProgressImport) throws {
        guard prepared.expectedEpoch == epoch,
              prepared.expectedRevision == state.revision,
              saveError == nil, pendingState == nil else {
            throw ProgressCommandError.staleImport
        }
        try replace(with: prepared.state)
    }

    /// Explicit "start over": replacement must preserve the old bytes and save
    /// successfully before either the displayed state or recovery screen changes.
    func resetProgress() throws { try replace(with: ProgressState()) }

    private func replace(with replacement: ProgressState) throws {
        try store.replace(with: replacement)
        state = replacement
        FeltAnnouncements.markTold(in: replacement)
        epoch = UUID()
        pendingState = nil
        unreadable = nil
        saveError = nil
    }

    func retrySave() {
        guard unreadable == nil else { return }
        guard let pendingState else { save(); return }
        do {
            try store.save(pendingState)
            state = pendingState
            self.pendingState = nil
            saveError = nil
        } catch {
            saveError = String(describing: error)
        }
    }

    #if DEBUG
    private func injectTableSaveFailureIfRequested(candidate: ProgressState) throws {
        let environment = ProcessInfo.processInfo.environment
        guard !tableSaveFailureConsumed,
              environment["GT_TEST_STORE_ID"].flatMap(UUID.init(uuidString:)) != nil else { return }
        let gradedDecision = environment["GT_TEST_TABLE_SAVE_FAILURE"] == "1"
            && candidate.recentEvidence.filter({ $0.key.mode == "table" }).count
                > state.recentEvidence.filter({ $0.key.mode == "table" }).count
        let questSkip = environment["GT_TEST_FREE_PLAY_REVIEW_SAVE_FAILURE"] == "1"
            && state.freePlayQuest?.response == nil
            && candidate.freePlayQuest?.response.map { $0.category == nil } == true
        let replayStart = environment["GT_TEST_REPLAY_SAVE_FAILURE"] == "start"
            && state.courseReview == nil && candidate.courseReview != nil && candidate.replayReturn != nil
        let replayDone = environment["GT_TEST_REPLAY_SAVE_FAILURE"] == "done"
            && state.courseReview?.phase == .finished && state.replayReturn != nil && candidate.courseReview == nil
        guard gradedDecision || questSkip || replayStart || replayDone else { return }
        tableSaveFailureConsumed = true
        throw CocoaError(.fileWriteUnknown)
    }

    private func injectOpeningSaveFailureIfRequested(candidate: ProgressState) throws {
        let environment = ProcessInfo.processInfo.environment
        guard !openingSaveFailureConsumed,
              environment["GT_TEST_STORE_ID"].flatMap(UUID.init(uuidString:)) != nil,
              let phase = environment["GT_TEST_OPENING_SAVE_FAILURE"] else { return }
        let matches: Bool
        switch phase {
        case "answer":
            matches = candidate.pendingFirstLesson?.responses != state.pendingFirstLesson?.responses
                && candidate.pendingFirstLesson != nil && state.pendingFirstLesson != nil
        case "completion":
            matches = candidate.firstLessonCompleted == true && state.firstLessonCompleted != true
                && candidate.pendingFirstLesson == nil && state.pendingFirstLesson != nil
        case "dismissal":
            matches = candidate.openingDismissed == true && state.openingDismissed != true
                && candidate.firstLessonCompleted == state.firstLessonCompleted
        default: matches = false
        }
        guard matches else { return }
        openingSaveFailureConsumed = true
        throw CocoaError(.fileWriteUnknown)
    }
    #endif

    private func saveGradedDraft<Session: GradedSession>(
        _ path: WritableKeyPath<ProgressState, Session?>, id: String, ordinal: Int,
        input: SavedDrillDraftInput, expectedEpoch: UUID) -> Bool {
        guard expectedEpoch == epoch, let session = state[keyPath: path], session.id == id,
              let draft = session.draft(for: ordinal, input: input) else { return false }
        if session.draft == draft { return true }
        return commit { $0[keyPath: path]?.draft = draft }
    }

    /// One disk transaction holds the grade, FSRS state, daily count and reveal.
    /// Repeating the same command cannot count the answer twice. `fits` adds checks
    /// for one kind of session; `then` runs inside the same transaction.
    private func commitGradedAnswer<Session: GradedSession>(
        _ path: WritableKeyPath<ProgressState, Session?>, id: String, attemptID: String,
        ordinal: Int, band: GradeBand, mode: String, language: String, assisted: Bool,
        input: Data, reveal: Data, eligibleSeconds: Double?, interval: IntervalAnswer?,
        evLoss: Double?, now: Date, expectedEpoch: UUID,
        fits: (Session) -> Bool = { _ in true },
        then: (inout ProgressState, Session) -> Void = { _, _ in }) -> Bool {
        guard expectedEpoch == epoch, let session = state[keyPath: path], session.id == id,
              !attemptID.isEmpty, !input.isEmpty, !reveal.isEmpty,
              eligibleSeconds.map({ $0.isFinite && $0 >= 0 }) ?? true else { return false }
        switch session.acceptsAnswer(attemptID: attemptID, ordinal: ordinal) {
        case .alreadyApplied: return true
        case .refused: return false
        case .apply: break
        }
        guard fits(session), let concept = session.concept(at: ordinal) else { return false }
        let assisted = session.isAssisted(assisted, ordinal: ordinal)
        return commit { candidate in
            candidate.recordGradedAnswer(
                concept: concept, band: band, mode: mode, formatVersion: session.formatVersion,
                language: language, assisted: assisted, attemptID: attemptID, interval: interval,
                evLoss: evLoss, eligibleSeconds: eligibleSeconds, level: session.level(at: ordinal),
                now: now, scheduler: scheduler)
            candidate[keyPath: path]?.reveal(RoundAnswer(
                attemptID: attemptID, ordinal: ordinal, band: band, submittedAt: now,
                input: input, reveal: reveal, assisted: assisted), concept: concept)
            then(&candidate, session)
        }
    }

    private func nextGradedQuestion<Session: GradedSession>(
        _ path: WritableKeyPath<ProgressState, Session?>, id: String, afterOrdinal: Int,
        expectedEpoch: UUID) -> Bool {
        guard expectedEpoch == epoch, let session = state[keyPath: path],
              session.id == id else { return false }
        switch session.acceptsNext(afterOrdinal: afterOrdinal) {
        case .alreadyApplied: return true
        case .refused: return false
        case .apply: return commit { $0[keyPath: path]?.moveOn() }
        }
    }

    @discardableResult
    private func commit(startsDetailedTracking: Bool = true, keepFailedCandidate: Bool = true,
                        _ mutate: (inout ProgressState) -> Void) -> Bool {
        guard unreadable == nil, saveError == nil else { return false }
        var candidate = state
        mutate(&candidate)
        candidate.revision += 1
        if startsDetailedTracking && candidate.detailedTrackingStartedAt == nil {
            candidate.detailedTrackingStartedAt = Date()
        }
        do {
            #if DEBUG
            try injectOpeningSaveFailureIfRequested(candidate: candidate)
            try injectTableSaveFailureIfRequested(candidate: candidate)
            #endif
            try store.save(candidate)
            state = candidate
            return true
        } catch {
            if keepFailedCandidate { pendingState = candidate }
            saveError = String(describing: error)
            return false
        }
    }

    private func save() {
        guard unreadable == nil else { return }
        do {
            try store.save(state)
            saveError = nil
        } catch {
            saveError = String(describing: error)
        }
    }

    #if DEBUG
    /// Mid-path demo state: unit 1 cleared, unit 2 started, two concepts due for
    /// review, one stuck, and enough interval answers for a calibration readout.
    static func demoState() -> ProgressState {
        var s = ProgressState()
        let now = Date()

        func study(_ c: Concept, correct: Int, total: Int, tier: MasteryTier,
                   dueInDays: Double, misses: Int = 0) {
            let due = now.addingTimeInterval(86400 * dueInDays)
            // Due concepts still need a legal review chronology. The old fixed
            // `now - 2 days` value landed after the demo's three-days-overdue date,
            // so every answer save from a seeded screenshot state was rejected.
            let lastReview = min(now.addingTimeInterval(-86400 * 2),
                                 due.addingTimeInterval(-86400))
            s.updateRecord(for: c) {
                $0.correct = correct; $0.total = total; $0.tier = tier
                $0.consecutiveMisses = misses
                $0.proficientAt = tier >= .proficient ? now.addingTimeInterval(-86400 * 3) : nil
                $0.masteredAt = tier == .mastered ? now.addingTimeInterval(-86400 * 2) : nil
                $0.review = ReviewState(stability: 6, difficulty: 5,
                                        lastReview: lastReview, due: due,
                                        reps: 3)
            }
        }
        study(.showdown, correct: 18, total: 20, tier: .mastered, dueInDays: 6)
        study(.potMath, correct: 14, total: 16, tier: .proficient, dueInDays: 1)
        study(.position, correct: 11, total: 15, tier: .familiar, dueInDays: -1)
        study(.combos, correct: 9, total: 14, tier: .familiar, dueInDays: -2)
        // 8 misses, not 3: past shouldStopDrilling, so the sweep photographs 오늘's
        // 막힌 개념 panel too — at 3 the "stuck" state only ever reached 기록's row.
        study(.potOdds, correct: 4, total: 12, tier: .attempted, dueInDays: -3, misses: 8)
        study(.equitySense, correct: 6, total: 9, tier: .familiar, dueInDays: 2)

        for id in ["u1-showdown", "u1-potMath", "u1-position", "u1-combos", "u1-boss",
                   "u2-potOdds"] {
            s.nodes[id] = NodeRecord(cleared: true, clearedAt: now, attempts: 1)
        }
        // Tried once and under the pass mark, so the path shows its best score.
        s.nodes["u2-equitySense"] = NodeRecord(attempts: 1, best: LessonScore(right: 1, questions: 3))
        // The steps these tiers show, as a schema-5 upgrade marks them (D53).
        ProgressionStore.markStepsReached(&s)

        // Deliberately overconfident: tight intervals that mostly miss, which is the
        // state the calibration copy is written for.
        let truths: [(Double, Double, Double)] = [
            (40, 5, 52), (30, 4, 31), (55, 6, 70), (25, 5, 26),
            (60, 5, 44), (35, 4, 36), (20, 3, 38), (48, 5, 62),
            (33, 4, 33), (44, 5, 58), (28, 4, 29), (52, 5, 66),
        ]
        for (i, t) in truths.enumerated() {
            let iv = IntervalAnswer(point: t.0, lo: t.0 - t.1, hi: t.0 + t.1, truth: t.2)
            s.append(AnswerRecord(concept: .equitySense,
                                  at: now.addingTimeInterval(-Double(i) * 3600),
                                  correct: iv.containsTruth, interval: iv))
        }

        // A spread of EV-graded answers, so 기록's 결정 card has something to average.
        // Mixed on purpose: two clean choices, a leak, and one real blunder.
        for (i, loss) in [0.0, 0.0, 0.3, 1.4, 0.0, 2.9].enumerated() {
            s.append(AnswerRecord(concept: .evLoss,
                                  at: now.addingTimeInterval(-Double(i) * 1800),
                                  correct: loss == 0, evLoss: loss))
        }

        // Answered days, so Progress has decisions studied and a journal to show.
        for (days, concept, count) in [(6.0, Concept.showdown, 40), (3, .potMath, 35), (1, .position, 30), (0, .equitySense, 12)] {
            var summary = DailyPracticeSummary(key: DailyPracticeKey(day: DayKey(now.addingTimeInterval(-86400 * days)),
                concept: concept.rawValue, mode: "path", formatVersion: 1, language: "ko", assisted: false))
            summary.exact = count
            s.dailySummaries.append(summary)
        }

        s.streak = StreakRecord(current: 12, longest: 12, lastSessionDay: DayKey(now),
                                freezesRemaining: 2, lastFreezeEarnedDay: DayKey(now))
        return s
    }
    #endif
}
