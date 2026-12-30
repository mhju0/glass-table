// Copyright (c) 2026 Michael Ju (github.com/mhju0)

/// One unit of the recommended Learn path: Unit A, Unit B, then the core table units and
/// the two completion units, in the order Learn has always recommended them. The guided
/// practice hand and the electives are optional extras and stay outside the path.
public enum LearnPathUnit: Hashable, Sendable {
    case unitA
    case unitB
    case table(TableCourseUnit)

    public static let path: [Self] = [.unitA, .unitB]
        + (TableCourseUnit.corePath + TableCourseUnit.completionPractice).map(Self.table)

    public var id: String {
        switch self {
        case .unitA: "unitA"
        case .unitB: "unitB"
        case .table(let unit): unit.rawValue
        }
    }

    /// 1-based position in the path; nil for the optional units outside it.
    public var pathNumber: Int? { Self.path.firstIndex(of: self).map { $0 + 1 } }

    public var lessons: [LearnPathLesson] {
        switch self {
        case .unitA: UnitALesson.allCases.map(LearnPathLesson.unitA)
        case .unitB: UnitBLesson.allCases.map(LearnPathLesson.unitB)
        case .table(let unit): unit.lessons.map(LearnPathLesson.table)
        }
    }

    public func title(in language: LearningLanguage) -> String {
        switch self {
        case .unitA: language.text("한 판 따라가기", "Follow a hand")
        case .unitB: language.text("누가 이길까요?", "Decide who wins")
        case .table(let unit): unit.title(in: language)
        }
    }

    /// The scope that reviews this unit's lessons together.
    var reviewScope: CourseReviewScope {
        switch self {
        case .unitA: .unitA
        case .unitB: .unitB
        case .table(let unit): .tableUnit(unit)
        }
    }
}

public enum LearnPathLesson: Hashable, Sendable {
    case unitA(UnitALesson)
    case unitB(UnitBLesson)
    case table(TableCourseLesson)

    public var unit: LearnPathUnit {
        switch self {
        case .unitA: .unitA
        case .unitB: .unitB
        case .table(let lesson): .table(lesson.unit)
        }
    }

    public var id: String {
        switch self {
        case .unitA(let lesson): lesson.rawValue
        case .unitB(let lesson): lesson.rawValue
        case .table(let lesson): lesson.rawValue
        }
    }

    public func title(in language: LearningLanguage) -> String {
        switch self {
        case .unitA(let lesson): lesson.title(in: language)
        case .unitB(let lesson): lesson.title(in: language)
        case .table(let lesson): lesson.title(in: language)
        }
    }

    /// One sentence naming what the learner can do after this lesson.
    public func outcome(in language: LearningLanguage) -> String {
        guard let entry = LearnLessonOutcomes.table[id] else { return "" }
        return language.text(entry.ko, entry.en)
    }

    /// Whole minutes a lesson takes, assuming about 45 seconds per question, at least one.
    public var estimatedMinutes: Int {
        max(1, (questionCount * 45 + 59) / 60)
    }

    /// Scheduled questions, excluding worked examples and optional retries.
    public var questionCount: Int {
        switch self {
        case .unitA(let lesson):
            UnitAContentV1.activities(for: lesson).filter { $0.kind == .question }.count
        case .unitB(.pairComparison):
            PairLessonProgress.answerTotal
        case .unitB(let lesson):
            UnitBContentV1.activities(for: lesson).filter { $0.kind != .example }.count
        case .table(let lesson):
            lesson.unit.activities(for: lesson).filter { !$0.isExample }.count
        }
    }

    /// The mixed check that closes a unit.
    public var isUnitCheck: Bool {
        self == .unitB(.checkpoint) || self == .table(.c9) || self == .table(.d6)
    }

    /// Uses only a bank authored for this lesson. Shared objectives feed unit reviews.
    var reviewEntry: CourseReviewSkill? { CourseReviewSkill(rawValue: id) }
}

public enum LearnLessonStatus: Equatable, Sendable {
    case done
    /// The one lesson the path recommends now.
    case current
    /// Saved progress in a unit started ahead of the path; it stays resumable.
    case started
    case locked
}

/// Where a card leads. Locked cards, and finished lessons with nothing to replay yet,
/// lead nowhere.
public enum LearnLessonDestination: Equatable, Sendable {
    /// Opens the unit, which starts or resumes its saved lesson.
    case unit(LearnPathUnit)
    /// Fresh questions on a finished lesson, or on its unit.
    case review(CourseReviewScope)
    /// Saved results when this lesson has no immediate review.
    case lessonResult(LearnLessonScore)
}

public struct LearnLessonScore: Equatable, Sendable {
    public let firstRight: Int
    public let questionCount: Int
    public let retryRight: Int
    public let retryCount: Int

    init(pairBest: Int) {
        firstRight = pairBest
        questionCount = PairLessonProgress.soloTotal
        retryRight = 0
        retryCount = 0
    }

    init(_ result: UnitALessonResult) {
        firstRight = result.firstRight
        questionCount = result.questionCount
        retryRight = result.retryRight
        retryCount = result.retryCount
    }

    init(_ result: UnitBLessonResult) {
        firstRight = result.firstRight
        questionCount = result.questionCount
        retryRight = result.retryRight
        retryCount = result.retryCount
    }

    init(_ result: TableCourseLessonResult) {
        firstRight = result.firstRight
        questionCount = result.questionCount
        retryRight = result.retryRight
        retryCount = result.retryCount
    }
}

public struct LearnSavedResult: Identifiable, Equatable, Sendable {
    public let lesson: LearnPathLesson
    public let score: LearnLessonScore
    public var id: String { lesson.id }
}

public extension LearnPathUnit {
    func savedResults(in state: ProgressState, includeStandalonePair: Bool = false) -> [LearnSavedResult] {
        let results: [LearnSavedResult]
        switch self {
        case .unitA:
            results = (state.unitA?.completedResults ?? []).map { .init(lesson: .unitA($0.lesson), score: .init($0)) }
        case .unitB:
            results = (state.unitB?.completedResults ?? []).map {
                .init(lesson: .unitB($0.lesson), score: .init($0.withLatestPairBest(state.pairLesson)))
            }
            if includeStandalonePair, let best = state.pairLesson?.bestFirstRight,
               !results.contains(where: { $0.lesson == .unitB(.pairComparison) }) {
                return results + [.init(lesson: .unitB(.pairComparison), score: .init(pairBest: best))]
            }
        case .table(let unit):
            results = (state.progress(in: unit)?.completedResults ?? []).map { .init(lesson: .table($0.lesson), score: .init($0)) }
        }
        return results
    }
}

public struct LearnPathCard: Identifiable, Equatable, Sendable {
    public let unit: LearnPathUnit
    public let lesson: LearnPathLesson
    /// 1-based position in the unit.
    public let number: Int
    public let savedScore: LearnLessonScore?
    public let status: LearnLessonStatus
    public let destination: LearnLessonDestination?
    /// The saved lesson has answers or results to come back to.
    public let resumes: Bool

    public var id: String { lesson.id }
    public var opens: Bool { destination != nil }
}

public struct LearnPathUnitRow: Identifiable, Equatable, Sendable {
    public let unit: LearnPathUnit
    /// 1-based position in the path.
    public let number: Int
    public let cards: [LearnPathCard]

    public var id: String { unit.id }
    public var doneCount: Int { cards.filter { $0.status == .done }.count }
    public var scoredCount: Int { cards.filter { $0.savedScore != nil }.count }
    public var isLocked: Bool { cards.allSatisfy { $0.status == .locked } }
}

/// The Learn tab's guided path. The current lesson is the first unfinished lesson along
/// the path. Lessons after it are locked; finished lessons replay as review.
public struct LearnPath: Equatable, Sendable {
    public let units: [LearnPathUnitRow]
    /// The unit the deck shows: the current lesson's, or the last one once all are done.
    public let currentUnitIndex: Int
    /// The current lesson in that unit; `nil` once the path is complete.
    public let currentLessonIndex: Int?

    public var currentUnit: LearnPathUnitRow { units[currentUnitIndex] }
    public var isComplete: Bool { currentLessonIndex == nil }
    public var lessonCount: Int { units.reduce(0) { $0 + $1.cards.count } }
    public var doneLessonCount: Int { units.reduce(0) { $0 + $1.doneCount } }
    public var scoredLessonCount: Int { units.reduce(0) { $0 + $1.scoredCount } }
    public var doneUnitCount: Int { units.filter { $0.doneCount == $0.cards.count }.count }

    public func allowsOpening(_ unit: TableCourseUnit) -> Bool {
        units.first { $0.unit == .table(unit) }?.isLocked != true
    }

    /// The card the deck opens on: the current lesson, else the last lesson.
    public var deckStartIndex: Int { currentLessonIndex ?? currentUnit.cards.count - 1 }

    public init(state: ProgressState) {
        let paths = LearnPathUnit.path
        let saved = paths.map { Self.saved(in: $0, state: state) }
        let current = saved.firstIndex { !($0?.finished ?? false) }
        let studied = Set(CourseReviewSession.studiedLessons(in: state))
        func canOpenReview(_ scope: CourseReviewScope) -> Bool {
            guard let active = state.courseReview else { return true }
            return active.scope == scope && active.phase != .finished
        }
        var units: [LearnPathUnitRow] = []
        for (index, unit) in paths.enumerated() {
            let progress = saved[index]
            let lessons = unit.lessons
            let scores = Dictionary(uniqueKeysWithValues: unit.savedResults(in: state).map { ($0.lesson, $0.score) })
            let unitReview = unit.reviewScope
            let reviewsUnit = canOpenReview(unitReview)
                && !CourseReviewSession.eligibleSkills(in: state, scope: unitReview).isEmpty
            let cards = lessons.enumerated().map { number, lesson in
                let status: LearnLessonStatus
                var resumes = false
                if let progress {
                    if progress.finished || number < progress.lessonIndex {
                        status = .done
                    } else if number == progress.lessonIndex {
                        status = index == current ? .current : .started
                        resumes = progress.resumes
                    } else {
                        status = .locked
                    }
                } else {
                    status = index == current && number == 0 ? .current : .locked
                }
                let destination: LearnLessonDestination?
                switch status {
                case .current, .started:
                    destination = .unit(unit)
                case .locked:
                    destination = nil
                case .done:
                    if let entry = lesson.reviewEntry, studied.contains(entry), canOpenReview(.lesson(entry)) {
                        destination = .review(.lesson(entry))
                    } else if reviewsUnit {
                        destination = .review(unitReview)
                    } else if let score = scores[lesson] {
                        destination = .lessonResult(score)
                    } else if progress?.finished == true {
                        destination = .unit(unit)
                    } else {
                        destination = nil
                    }
                }
                return LearnPathCard(unit: unit, lesson: lesson, number: number + 1, savedScore: scores[lesson], status: status,
                                     destination: destination, resumes: resumes)
            }
            units.append(LearnPathUnitRow(unit: unit, number: index + 1, cards: cards))
        }
        self.units = units
        currentUnitIndex = current ?? paths.count - 1
        currentLessonIndex = current.map { saved[$0]?.lessonIndex ?? 0 }
    }

    private struct Saved {
        let lessonIndex: Int
        let finished: Bool
        let resumes: Bool
    }

    private static func saved(in unit: LearnPathUnit, state: ProgressState) -> Saved? {
        switch unit {
        case .unitA:
            guard let progress = state.unitA else { return nil }
            return Saved(lessonIndex: UnitALesson.allCases.firstIndex(of: progress.lesson) ?? 0,
                         finished: progress.phase == .finished,
                         resumes: progress.phase != .lesson || progress.stepNumber > 1 || progress.selection != nil || state.unitACardDraft != nil)
        case .unitB:
            guard let progress = state.unitB else { return nil }
            let resumes = switch progress.phase {
            case .lesson: progress.stepNumber > 1 || progress.selection != nil || !progress.selectedCardIndices.isEmpty
            case .pairLesson: state.pairLesson != nil
            case .retry, .results, .finished: true
            }
            return Saved(lessonIndex: UnitBLesson.allCases.firstIndex(of: progress.lesson) ?? 0,
                         finished: progress.phase == .finished, resumes: resumes)
        case .table(let unit):
            guard let progress = state.progress(in: unit) else { return nil }
            return Saved(lessonIndex: unit.lessons.firstIndex(of: progress.lesson) ?? 0,
                         finished: progress.phase == .finished,
                         resumes: progress.phase != .lesson || progress.stepNumber > 1 || progress.selection != nil)
        }
    }
}
