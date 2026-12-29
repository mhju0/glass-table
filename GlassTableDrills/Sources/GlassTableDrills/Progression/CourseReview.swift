// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import Foundation
import GlassTableEngine

public enum CourseReviewSkill: String, CaseIterable, Codable, Identifiable, Sendable {
    case privateCards = "a1"
    case fiveCardHand = "a1-five-cards"
    case sharedBestFive = "a1-shared-five"
    case rankAndSuit = "a2"
    case cardSuit = "a2-suit"
    case suitStrength = "a2-suit-strength"
    case findPair = "a3"
    case streets = "a4"
    case endings = "a5"
    case pairBeatsHighCard = "b1"
    case pairComparison = "b2"
    case twoPair = "b3"
    case threeOfAKind = "b4"
    case straight = "b5"
    case flush = "b6"
    case fullHouse = "b7"
    case fourOfAKind = "b8"
    case straightFlush = "b9"
    case bestFive = "b10"
    case kickers = "b11"
    case highCardRanks = "b11-high-card"
    case twoPairRanks = "b11-two-pair"
    case fullHouseRanks = "b11-full-house"
    case boardPlays = "b12"
    case c1, c2, c3, c4, c5, c6, c7, c8, c9
    case d1, d2, d3, d4, d5
    case e1, e2, e3, e4, e5, e6
    case f1, f2, f3, f4, f5
    case g1, g2, g3, g4, g5, g6
    case h2, h3, h4, h5, h6
    case j1, j2, j3, j4, j5
    case k1, k2, k3, k4, k5
    case l1, l2, l3, l4, l5
    case d7, d8, m1, m2, m3, m4, m5, n1, n2, n3
    case journeyPosition, journeyRange, journeyPrice, journeyShowdown

    static let journeySkills: [Self] = [.journeyPosition, .journeyRange, .journeyPrice, .journeyShowdown]

    public var id: String { rawValue }
    public var isUnitA: Bool { rawValue.hasPrefix("a") }
    public var tableLesson: TableCourseLesson? { TableCourseLesson(rawValue: rawValue) }
    public var isLessonEntry: Bool { self == lessonEntry }

    private var lessonEntry: Self {
        switch self {
        case .fiveCardHand, .sharedBestFive: .privateCards
        case .cardSuit, .suitStrength: .rankAndSuit
        case .highCardRanks, .twoPairRanks, .fullHouseRanks: .kickers
        default: self
        }
    }

    public func lessonTitle(in language: LearningLanguage) -> String {
        switch self {
        case .journeyPosition: return language.text("자리와 프리플랍 규칙", "Seats and preflop rules")
        case .journeyRange: return language.text("보드와 레인지", "Board and range")
        case .journeyPrice: return language.text("팟과 콜 판단", "Pot and call decision")
        case .journeyShowdown: return language.text("쇼다운", "Showdown")
        default: break
        }
        let lessonID = lessonEntry.rawValue
        return UnitALesson(rawValue: lessonID)?.title(in: language)
            ?? UnitBLesson(rawValue: lessonID)?.title(in: language)
            ?? tableLesson?.title(in: language)
            ?? lessonID
    }

    public func title(in language: LearningLanguage) -> String {
        switch self {
        case .fiveCardHand: language.text("다섯 장으로 만든 패", "Five-card hands")
        case .sharedBestFive: language.text("공용 카드만 쓰기", "Using only the board")
        case .rankAndSuit: language.text("카드의 숫자와 글자", "Card ranks")
        case .cardSuit: language.text("카드 무늬", "Card suits")
        case .suitStrength: language.text("무늬는 모두 같은 힘", "Equal suit strength")
        case .kickers: language.text("원 페어의 키커", "Pair kickers")
        case .highCardRanks: language.text("하이 카드의 순서", "High-card order")
        case .twoPairRanks: language.text("투 페어의 순서", "Two-pair order")
        case .fullHouseRanks: language.text("풀하우스의 순서", "Full-house order")
        default: lessonTitle(in: language)
        }
    }

    fileprivate var lessonObjectives: [Self] {
        Self.allCases.filter { $0.lessonEntry == self }
    }
}

public extension TableCourseLesson {
    /// The capstone revisits existing objectives. It does not add duplicates to cumulative review.
    var reviewSkill: CourseReviewSkill? {
        switch self {
        case .h1: .d5
        case .i1: .e4
        case .i2: .e6
        case .i3: .f4
        case .i4: .h4
        case .i5: .bestFive
        default: CourseReviewSkill(rawValue: rawValue)
        }
    }
}

public enum CourseReviewScope: Codable, Equatable, Hashable, Sendable {
    case all
    case unitA
    case unitB
    case tableUnit(TableCourseUnit)
    case lesson(CourseReviewSkill)
    case replay(CourseReviewSkill)
    case spacedMastery
    case journeyPractice

    public func title(in language: LearningLanguage) -> String {
        switch self {
        case .journeyPractice: language.text("틀린 주제를 새 핸드로 복습", "Review missed topics on new hands")
        case .spacedMastery: language.text("새 문제로 복습", "Review with fresh questions")
        case .all: language.text("앞 과정의 복습 항목", "Review earlier course topics")
        case .unitA: language.text("A단원 복습", "Unit A review")
        case .unitB: language.text("B단원 복습", "Unit B review")
        case .tableUnit(let unit): unit.title(in: language)
        case .lesson(let skill), .replay(let skill): skill.lessonTitle(in: language)
        }
    }

    fileprivate func contains(_ skill: CourseReviewSkill) -> Bool {
        switch self {
        case .journeyPractice: CourseReviewSkill.journeySkills.contains(skill)
        case .spacedMastery: skill.tableLesson?.unit.usesSpacedReview == true
        case .all: !CourseReviewSkill.journeySkills.contains(skill)
        case .unitA: skill.isUnitA
        case .unitB: skill.rawValue.hasPrefix("b")
        case .tableUnit(.capstone): TableCourseUnit.capstone.lessons.contains { $0.reviewSkill == skill }
        case .tableUnit(.priceChance): skill == .d5 || skill.tableLesson?.unit == .priceChance
        case .tableUnit(let unit): skill.tableLesson?.unit == unit
        case .lesson(let entry): entry.lessonObjectives.contains(skill)
        case .replay(let entry): (entry == .d5 || entry == .bestFive) && skill == entry
        }
    }
}

public enum CourseReviewPhase: Equatable, Sendable {
    case question, retry, setResults, finished
}

public enum CourseReviewAction: Equatable, Sendable {
    case select(Int)
    /// Card position in the learner's private cards followed by the board.
    case toggleCard(Int)
    case submit
    case advance
}

public struct CourseReviewSetResult: Codable, Equatable, Sendable {
    public let firstRight: Int
    public let questionCount: Int
    public let retryRight: Int
    public let retryCount: Int
}

private struct CourseReviewItem: Codable, Equatable, Sendable {
    let skill: CourseReviewSkill
    let variant: Int

    func activity(in scope: CourseReviewScope) -> CourseReviewActivity? {
        if scope == .spacedMastery { return CourseReviewContent.spacedActivity(for: skill) }
        return CourseReviewContent.activity(for: skill, variant: variant)
    }
}

private enum CourseReviewAnswer: Codable, Equatable, Sendable {
    case choice(Int)
    case cards([Int])

    func isValid(for activity: CourseReviewActivity, submitted: Bool) -> Bool {
        switch self {
        case .choice(let index):
            return activity.kind == .choice && activity.choices(in: .english).indices.contains(index)
        case .cards(let indices):
            let available = activity.learner.count + activity.board.count
            return activity.kind == .bestFive
                && (submitted ? indices.count == 5 : (1...5).contains(indices.count))
                && indices == Set(indices).sorted()
                && indices.allSatisfy { (0..<available).contains($0) }
        }
    }

    func isCorrect(for activity: CourseReviewActivity) -> Bool {
        guard isValid(for: activity, submitted: true) else { return false }
        switch self {
        case .choice(let index):
            return index == activity.correctChoice
        case .cards(let indices):
            let cards = activity.learner + activity.board
            return compareHands(hero: indices.map { cards[$0] }, villain: cards) == 2
        }
    }
}

/// Frozen optional review. First answers bind to selected variants, while corrections
/// derive their item order from the actual misses in the current set.
public struct CourseReviewSession: Codable, Equatable, Sendable {
    public static let maximumSetSize = 5
    private static let singleLessonItemCount = 3

    public let scope: CourseReviewScope
    public let seed: UInt64
    private let contentVersion: Int
    private let items: [CourseReviewItem]
    private var setIndex = 0
    private var itemIndex = 0
    private var retryIndex = 0
    private var firstAnswers: [CourseReviewAnswer] = []
    private var retryAnswers: [CourseReviewAnswer] = []
    private var priorResults: [CourseReviewSetResult] = []
    private var draft: CourseReviewAnswer?
    private var finished = false

    public static func eligibleSkills(in state: ProgressState, scope: CourseReviewScope = .all,
                                      today: DayKey = DayKey(Date())) -> [CourseReviewSkill] {
        if scope == .spacedMastery { return state.masteryReviewDue(on: today) }
        if scope == .journeyPractice {
            let recorded = TableCourseUnit.completionPractice.flatMap {
                state.progress(in: $0)?.completedResults ?? []
            }
            let missed = Set(recorded.flatMap { $0.missedJourneySkills ?? [] })
            return CourseReviewSkill.journeySkills.filter(missed.contains)
        }
        return legacySkills(in: state, scope: scope).filter { $0.tableLesson?.unit.usesSpacedReview != true }
    }

    private static func legacySkills(in state: ProgressState, scope: CourseReviewScope) -> [CourseReviewSkill] {
        var studied = Set(state.unitA?.completedResults.map { $0.lesson.rawValue } ?? [])
        studied.formUnion(state.unitB?.completedResults.map { $0.lesson.rawValue } ?? [])
        if let a = state.unitA,
           a.phase == .retry || (a.phase == .lesson && a.stepNumber == a.stepCount && a.revealed) {
            studied.insert(a.lesson.rawValue)
        }
        if let b = state.unitB,
           b.phase == .retry || (b.phase == .lesson && b.stepNumber == b.stepCount && b.revealed) {
            studied.insert(b.lesson.rawValue)
        }
        if let pair = state.pairLesson, pair.bestFirstRight != nil || pair.completedActivities == 11 {
            studied.insert(CourseReviewSkill.pairComparison.rawValue)
        }
        for progress in state.tableCourse?.values ?? [:].values {
            studied.formUnion(studiedSkills(in: progress).map(\.rawValue))
        }
        if case .tableUnit(let unit) = scope, unit == .capstone || unit == .priceChance {
            guard let progress = state.progress(in: unit) else { return [] }
            return studiedSkills(in: progress).filter(scope.contains)
        }
        let taught = CourseReviewSkill.allCases.filter {
            $0.isLessonEntry && studied.contains($0.rawValue)
        }.flatMap(\.lessonObjectives)
        return taught.filter(scope.contains)
    }

    private static func studiedSkills(in progress: TableCourseProgress) -> [CourseReviewSkill] {
        var skills = progress.completedResults.compactMap { $0.lesson.reviewSkill }
        if progress.hasAnsweredLessonQuestions, let skill = progress.lesson.reviewSkill,
           !skills.contains(skill) {
            skills.append(skill)
        }
        return skills
    }

    public static func studiedLessons(in state: ProgressState, scope: CourseReviewScope = .all) -> [CourseReviewSkill] {
        eligibleSkills(in: state, scope: scope).filter(\.isLessonEntry)
    }

    public init?(scope: CourseReviewScope, eligibleSkills: [CourseReviewSkill], seed: UInt64) {
        let eligible = Set(eligibleSkills)
        let skills = CourseReviewSkill.allCases.filter { eligible.contains($0) && scope.contains($0) }
        guard let items = Self.makeItems(scope: scope, skills: skills, seed: seed) else { return nil }
        self.scope = scope
        self.seed = seed
        contentVersion = CourseReviewContent.version
        self.items = items
    }

    private static func makeItems(scope: CourseReviewScope, skills: [CourseReviewSkill],
                                  seed: UInt64) -> [CourseReviewItem]? {
        guard !skills.isEmpty else { return nil }
        if case .lesson(let entry) = scope, skills != entry.lessonObjectives { return nil }
        var rng = SplitMix64(seed: seed)
        var items: [CourseReviewItem] = []
        for skill in scheduledSkills(scope: scope, skills: skills, rng: &rng) {
            if scope == .spacedMastery {
                guard CourseReviewContent.spacedActivity(for: skill) != nil else { return nil }
                items.append(CourseReviewItem(skill: skill, variant: 0))
                continue
            }
            let count = CourseReviewContent.variantCount(for: skill)
            let needed: Int
            if scope == .journeyPractice {
                needed = 2
            } else if case .lesson = scope, skills.count == 1 {
                needed = singleLessonItemCount
            } else {
                needed = 1
            }
            guard count >= needed else { return nil }
            let first = Int(rng.next() % UInt64(count))
            for offset in 0..<needed {
                items.append(CourseReviewItem(skill: skill, variant: (first + offset) % count))
            }
        }
        return items
    }

    private static func scheduledSkills(scope: CourseReviewScope, skills: [CourseReviewSkill],
                                        rng: inout SplitMix64) -> [CourseReviewSkill] {
        switch scope {
        case .lesson, .replay:
            return skills
        case .unitA, .unitB, .tableUnit, .spacedMastery, .journeyPractice:
            return shuffledSkills(skills, rng: &rng)
        case .all:
            var first = shuffledSkills(skills.filter(\.isUnitA), rng: &rng)
            var second = shuffledSkills(skills.filter { !$0.isUnitA }, rng: &rng)
            guard !first.isEmpty && !second.isEmpty else { return first + second }
            if rng.next() & 1 == 1 { swap(&first, &second) }

            var mixed: [CourseReviewSkill] = []
            while !first.isEmpty && !second.isEmpty {
                mixed.append(first.removeLast())
                mixed.append(second.removeLast())
            }
            mixed.append(contentsOf: first.reversed())
            mixed.append(contentsOf: second.reversed())
            return mixed
        }
    }

    private static func shuffledSkills(_ skills: [CourseReviewSkill], rng: inout SplitMix64)
        -> [CourseReviewSkill] {
        var shuffled = skills
        for index in shuffled.indices.dropFirst().reversed() {
            let other = Int(rng.next() % UInt64(index + 1))
            shuffled.swapAt(index, other)
        }
        return shuffled
    }

    public var skills: [CourseReviewSkill] {
        let enrolled = Set(items.map(\.skill))
        return CourseReviewSkill.allCases.filter(enrolled.contains)
    }

    public var itemCount: Int { items.count }
    public var setCount: Int { (itemCount + Self.maximumSetSize - 1) / Self.maximumSetSize }
    public var setNumber: Int { setItems.isEmpty ? 0 : setIndex + 1 }
    public var coveredCount: Int {
        priorResults.reduce(firstAnswers.count) { $0 + $1.questionCount }
    }

    private var setItems: ArraySlice<CourseReviewItem> {
        guard (0..<setCount).contains(setIndex) else { return [] }
        let start = setIndex * Self.maximumSetSize
        return items[start..<min(start + Self.maximumSetSize, itemCount)]
    }

    private var missedItems: [CourseReviewItem] {
        zip(setItems, firstAnswers).compactMap { item, answer in
            guard let activity = item.activity(in: scope), !answer.isCorrect(for: activity) else { return nil }
            return item
        }
    }

    public var phase: CourseReviewPhase {
        if finished { return .finished }
        if itemIndex < setItems.count { return .question }
        return retryIndex < missedItems.count ? .retry : .setResults
    }

    private var currentItem: CourseReviewItem? {
        switch phase {
        case .question:
            guard (0..<setItems.count).contains(itemIndex) else { return nil }
            return setItems[setItems.startIndex + itemIndex]
        case .retry:
            let missed = missedItems
            return missed.indices.contains(retryIndex) ? missed[retryIndex] : nil
        case .setResults, .finished:
            return nil
        }
    }

    public var activity: CourseReviewActivity? { currentItem?.activity(in: scope) }
    public var currentSkill: CourseReviewSkill? { currentItem?.skill }
    public var selection: Int? {
        if case .choice(let index) = draft { return index }
        return nil
    }

    public var selectedCardIndices: Set<Int> {
        if case .cards(let indices) = draft { return Set(indices) }
        return []
    }

    public var revealed: Bool {
        guard currentItem != nil else { return false }
        switch phase {
        case .question: return firstAnswers.count > itemIndex
        case .retry: return retryAnswers.count > retryIndex
        case .setResults, .finished: return false
        }
    }

    public var canSubmit: Bool {
        guard !revealed, let activity, let draft else { return false }
        return draft.isValid(for: activity, submitted: true)
    }

    public var answeredCorrectly: Bool? {
        guard revealed, let activity, let draft else { return nil }
        return draft.isCorrect(for: activity)
    }

    public var stepCount: Int { phase == .retry ? retryCount : questionCount }
    public var stepNumber: Int {
        switch phase {
        case .question: return currentItem == nil ? 0 : itemIndex + 1
        case .retry: return currentItem == nil ? 0 : retryIndex + 1
        case .setResults, .finished: return questionCount
        }
    }

    public var questionCount: Int { setItems.count }
    public var firstRight: Int {
        zip(setItems, firstAnswers).filter { item, answer in
            item.activity(in: scope).map { answer.isCorrect(for: $0) } ?? false
        }.count
    }
    public var retryCount: Int { missedItems.count }
    public var retryRight: Int {
        zip(missedItems, retryAnswers).filter { item, answer in
            item.activity(in: scope).map { answer.isCorrect(for: $0) } ?? false
        }.count
    }

    private var currentResult: CourseReviewSetResult {
        CourseReviewSetResult(firstRight: firstRight, questionCount: questionCount,
                              retryRight: retryRight, retryCount: retryCount)
    }

    public var completedResults: [CourseReviewSetResult] {
        phase == .setResults || phase == .finished ? priorResults + [currentResult] : priorResults
    }

    public var isValid: Bool {
        guard contentVersion == CourseReviewContent.version,
              (1...CourseReviewSkill.allCases.count).contains(itemCount),
              skills.allSatisfy(scope.contains),
              items == Self.makeItems(scope: scope, skills: skills, seed: seed),
              items.allSatisfy({ $0.activity(in: scope) != nil }),
              (0..<setCount).contains(setIndex), priorResults.count == setIndex,
              priorResults.allSatisfy({ result in
                  result.questionCount == Self.maximumSetSize
                      && (0...result.questionCount).contains(result.firstRight)
                      && result.retryCount == result.questionCount - result.firstRight
                      && (0...result.retryCount).contains(result.retryRight)
              }),
              !finished || setIndex == setCount - 1,
              (0...setItems.count).contains(itemIndex),
              firstAnswers.count <= setItems.count,
              answersAreValid(firstAnswers, for: setItems)
        else { return false }

        let missed = missedItems
        guard (0...missed.count).contains(retryIndex), retryAnswers.count <= missed.count,
              answersAreValid(retryAnswers, for: missed)
        else { return false }

        if itemIndex < setItems.count {
            return !finished && retryIndex == 0 && retryAnswers.isEmpty
                && draftMatches(firstAnswers, cursor: itemIndex)
        }
        guard firstAnswers.count == setItems.count else { return false }
        if retryIndex < missed.count {
            return !finished && draftMatches(retryAnswers, cursor: retryIndex)
        }
        return retryAnswers.count == missed.count && draft == nil
    }

    public func isValid(in state: ProgressState) -> Bool {
        if case .replay = scope, state.schemaVersion < 21 { return false }
        if case .tableUnit(let unit) = scope, state.schemaVersion < unit.minimumSchemaVersion {
            return false
        }
        if scope == .spacedMastery {
            return isValid && state.schemaVersion >= 15 && skills.allSatisfy {
                state.masteryReview?[$0.id]?.finished == false
            }
        }
        if scope == .journeyPractice {
            return isValid && state.schemaVersion >= 16
                && Set(skills).isSubset(of: Set(Self.eligibleSkills(in: state, scope: scope)))
        }
        return isValid && Set(skills).isSubset(of: Set(Self.legacySkills(in: state, scope: scope)))
    }

    private func answersAreValid<Items: Collection>(_ answers: [CourseReviewAnswer], for items: Items)
        -> Bool where Items.Element == CourseReviewItem {
        zip(items, answers).allSatisfy { item, answer in
            item.activity(in: scope).map { answer.isValid(for: $0, submitted: true) } ?? false
        }
    }

    private func draftMatches(_ answers: [CourseReviewAnswer], cursor: Int) -> Bool {
        guard let activity else { return false }
        if answers.count == cursor {
            return draft?.isValid(for: activity, submitted: false) ?? true
        }
        return answers.count == cursor + 1 && draft == answers.last
    }

    @discardableResult
    public mutating func apply(_ action: CourseReviewAction) -> Bool {
        guard isValid, phase != .finished else { return false }
        switch action {
        case .select(let index):
            let answer = CourseReviewAnswer.choice(index)
            guard !revealed, let activity, answer != draft,
                  answer.isValid(for: activity, submitted: false)
            else { return false }
            draft = answer
        case .toggleCard(let index):
            guard !revealed, let activity, activity.kind == .bestFive,
                  (0..<(activity.learner.count + activity.board.count)).contains(index)
            else { return false }
            var selected = selectedCardIndices
            if selected.remove(index) == nil {
                guard selected.count < 5 else { return false }
                selected.insert(index)
            }
            draft = selected.isEmpty ? nil : .cards(selected.sorted())
        case .submit:
            guard canSubmit, let draft else { return false }
            if phase == .retry { retryAnswers.append(draft) }
            else { firstAnswers.append(draft) }
        case .advance:
            switch phase {
            case .question:
                guard revealed else { return false }
                itemIndex += 1
            case .retry:
                guard revealed else { return false }
                retryIndex += 1
            case .setResults:
                if setIndex + 1 == setCount {
                    finished = true
                } else {
                    priorResults.append(currentResult)
                    setIndex += 1
                    itemIndex = 0
                    retryIndex = 0
                    firstAnswers = []
                    retryAnswers = []
                }
            case .finished:
                return false
            }
            draft = nil
        }
        return true
    }
}
