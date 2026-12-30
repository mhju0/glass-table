// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import GlassTableEngine

/// A "whose cards are these?" question answered by tapping cards on the table.
///
/// The table never names the groups, so the answer is not printed beside the cards.
/// The saved answer stays the activity's two-choice index: a right pick records the
/// right choice and any other full pick records the other one.
public struct CardOwnershipPick: Equatable, Sendable {
    public enum Target: Equatable, Sendable {
        /// The learner's own two cards.
        case privateCards
        /// The cards in the middle that every player uses.
        case sharedCards
    }

    public let target: Target
    public let mine: [Card]
    public let shared: [Card]

    public init(target: Target, mine: [Card], shared: [Card]) {
        self.target = target
        self.mine = mine
        self.shared = shared
    }

    /// The cards a right answer picks, and so how many the learner must pick.
    public var answer: Set<Card> { Set(target == .privateCards ? mine : shared) }
    public var required: Int { answer.count }

    /// The seat across the table, named so "only you" has someone to compare against.
    public static func opponentName(in language: LearningLanguage) -> String {
        language.text("마이클", "Mike")
    }

    public func prompt(in language: LearningLanguage) -> String {
        switch target {
        case .privateCards:
            language.text("나만 쓸 수 있는\n카드 \(required)장을 골라요", "Tap the \(required) cards\nonly you can use")
        case .sharedCards:
            language.text("마이클도 쓸 수 있는\n카드를 골라요", "Tap the cards\nMike can use too")
        }
    }

    /// Two short lines under "That's right" or "Not quite".
    public func feedback(correct: Bool, in language: LearningLanguage) -> String {
        switch (target, correct) {
        case (.privateCards, true), (.sharedCards, true):
            language.text("내 카드 \(mine.count)장은 나만 써요.\n가운데 카드는 모두 써요.",
                          "Your \(mine.count) cards are private.\nThe middle cards are shared.")
        case (.privateCards, false):
            language.text("가운데 카드는 모두 써요.\n내 자리 앞을 봐요.",
                          "Cards in the middle are shared.\nLook by your seat.")
        case (.sharedCards, false):
            language.text("내 카드는 나만 써요.\n가운데를 봐요.",
                          "Your own cards are private.\nLook in the middle.")
        }
    }

    /// The label a wrongly picked card gets on the table.
    public func wrongLabel(count: Int, in language: LearningLanguage) -> String {
        switch target {
        case .privateCards:
            language.text("마이클도 쓸 수 있어요", count == 1 ? "Mike can use this too" : "Mike can use these too")
        case .sharedCards:
            language.text("나만 쓸 수 있어요", count == 1 ? "Only you can use this" : "Only you can use these")
        }
    }
}

/// Selected cards or a legacy multiple-choice answer, tied to the current activity.
public struct CardOwnershipDraft: Codable, Equatable, Sendable {
    public enum CorrectionPhase: String, Codable, Sendable { case picking, wrong, correct }

    public let activityID: String
    public let cards: [String]
    private let legacyChoice: Bool?
    public let correctionPhase: CorrectionPhase?

    public var usesMultipleChoice: Bool { legacyChoice == true }

    public init?(activityID: String, picked: Set<Card>) {
        guard !picked.isEmpty else { return nil }
        self.activityID = activityID
        self.cards = picked.map(\.description).sorted()
        legacyChoice = nil
        correctionPhase = nil
    }

    public init(activityID: String, correction: CardOwnershipAttempt) {
        self.activityID = activityID
        cards = correction.picked.map(\.description).sorted()
        legacyChoice = nil
        correctionPhase = switch correction.phase {
        case .picking: .picking
        case .wrong: .wrong
        case .correct: .correct
        }
    }

    init(legacyChoiceActivityID: String) {
        activityID = legacyChoiceActivityID
        cards = []
        legacyChoice = true
        correctionPhase = nil
    }

    func isValid(activityID: String, pick: CardOwnershipPick, hasSelection: Bool, checkedCorrect: Bool?) -> Bool {
        guard self.activityID == activityID else { return false }
        if usesMultipleChoice { return hasSelection && cards.isEmpty && correctionPhase == nil }
        let selected = Set(cards)
        guard cards.count <= pick.required, selected.count == cards.count,
              selected.isSubset(of: Set((pick.mine + pick.shared).map(\.description))) else { return false }
        let isCorrectPick = selected == Set(pick.answer.map(\.description))
        if let correctionPhase {
            guard checkedCorrect == false else { return false }
            if correctionPhase == .picking { return true }
            return cards.count == pick.required && (correctionPhase == .correct) == isCorrectPick
        }
        guard !cards.isEmpty else { return false }
        if let checkedCorrect {
            return cards.count == pick.required && isCorrectPick == checkedCorrect
        }
        return true
    }
}

/// Tracks the picks on screen. The score records the first check only.
public struct CardOwnershipAttempt: Equatable, Sendable {
    public enum Phase: Equatable, Sendable {
        case picking
        case correct
        /// The picked cards that are not part of the answer.
        case wrong(Set<Card>)
    }

    public let pick: CardOwnershipPick
    public private(set) var picked: Set<Card> = []
    public private(set) var phase: Phase = .picking

    public init(pick: CardOwnershipPick) {
        self.pick = pick
    }

    /// Restores the unchecked pick or the particular cards the learner checked.
    public init(pick: CardOwnershipPick, restoring correct: Bool?, draft: CardOwnershipDraft? = nil) {
        self.pick = pick
        if let draft {
            for card in pick.mine + pick.shared where draft.cards.contains(card.description) { toggle(card) }
        }
        if correct == false, let correctionPhase = draft?.correctionPhase {
            switch correctionPhase {
            case .picking: break
            case .wrong: phase = .wrong(picked.subtracting(pick.answer))
            case .correct: phase = .correct
            }
            return
        }
        switch correct {
        case .some(true):
            picked = pick.answer
            phase = .correct
        case .some(false):
            phase = .wrong(picked.subtracting(pick.answer))
        case .none:
            break
        }
    }

    public var canCheck: Bool { phase == .picking && picked.count == pick.required }

    /// Picks or unpicks a card. A full pick ignores new cards until one is unpicked.
    @discardableResult
    public mutating func toggle(_ card: Card) -> Bool {
        guard phase == .picking, (pick.mine + pick.shared).contains(card) else { return false }
        if picked.contains(card) {
            picked.remove(card)
        } else {
            guard picked.count < pick.required else { return false }
            picked.insert(card)
        }
        return true
    }

    /// Grades a full pick. Returns whether it was right, or nil when it can't be checked.
    @discardableResult
    public mutating func check() -> Bool? {
        guard canCheck else { return nil }
        let wrong = picked.subtracting(pick.answer)
        phase = wrong.isEmpty ? .correct : .wrong(wrong)
        return wrong.isEmpty
    }

    /// Keeps the right picks and clears only the wrong ones.
    public mutating func tryAgain() {
        guard case .wrong = phase else { return }
        picked = picked.intersection(pick.answer)
        phase = .picking
    }

    /// The two-choice index the saved progress records for a checked pick.
    public static func choice(correct: Bool, rightIndex: Int, choiceCount: Int) -> Int {
        correct ? rightIndex : (0..<choiceCount).first { $0 != rightIndex } ?? rightIndex
    }
}
