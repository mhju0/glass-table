// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import GlassTableEngine

/// What the free table's Hint shows for the learner's current decision: the beginner
/// chart's pick and the price facts behind it. Built only from what the learner can see.
public struct PracticeHint: Equatable, Sendable {
    /// The beginner chart's pick, the same rule the hand review grades against.
    public let verdict: PracticeAction
    public let strength: PracticeCoachStep.Strength
    public let boardCount: Int
    public let madeHand: HandBrief?
    public let toCall: Int
    public let isAllInCall: Bool
    /// Net call cost after any unmatched chips are returned.
    public let callCost: Int
    /// The pot the learner can win once they call: today's pot when nothing is owed.
    public let potAfterCall: Int
    /// Share of `potAfterCall` a call must win to break even. Nil when nothing is owed.
    public let requiredEquityPercent: Int?
    /// The learner's estimated share at showdown, including split pots.
    public let winShare: Double?
    public var winPercent: Int? { winShare.map { Int(($0 * 100).rounded()) } }

    public var breakEvenShare: Double? {
        guard toCall > 0, potAfterCall > 0 else { return nil }
        return Double(callCost) / Double(potAfterCall)
    }

    public var isEstimateBelowBreakEven: Bool? {
        guard boardCount == 5, !hasPendingOpponentCall, !winIsSampled, let winShare, let breakEvenShare else { return nil }
        return winShare < breakEvenShare
    }
    /// A single-pot estimate cannot be compared with the call price when a live opponent
    /// cannot match the portion that the learner and another opponent can contest.
    public let hasContestedSidePot: Bool
    public let hasPendingOpponentCall: Bool
    /// False when some opponent's actions fit no hand and the estimate used every
    /// hand they could hold instead (`PracticeOpponentRead.followsActions`).
    public let winFollowsActions: Bool
    public let winIsSampled: Bool

    public init(verdict: PracticeAction, strength: PracticeCoachStep.Strength, boardCount: Int, toCall: Int,
                potAfterCall: Int, requiredEquityPercent: Int?, winShare: Double? = nil,
                winFollowsActions: Bool = true, winIsSampled: Bool = false, hasContestedSidePot: Bool = false,
                hasPendingOpponentCall: Bool = false, callCost: Int? = nil, madeHand: HandBrief? = nil,
                isAllInCall: Bool = false) {
        self.verdict = verdict
        self.strength = strength
        self.boardCount = boardCount
        self.madeHand = madeHand
        self.toCall = toCall
        self.isAllInCall = isAllInCall
        self.callCost = callCost ?? toCall
        self.potAfterCall = potAfterCall
        self.requiredEquityPercent = requiredEquityPercent
        self.winShare = hasContestedSidePot ? nil : winShare
        self.winFollowsActions = winFollowsActions
        self.winIsSampled = winIsSampled
        self.hasContestedSidePot = hasContestedSidePot
        self.hasPendingOpponentCall = hasPendingOpponentCall
    }

    public init?(table: PracticeTableState) {
        guard let facts = PracticeDecisionFacts(table: table),
              let hole = Card.parse(table.learnerHole.joined()),
              let board = Card.parse(table.visibleBoard.joined()) else { return nil }
        let strength = PracticeHandCoach.strength(hole: hole, board: board,
                                                  topPercent: facts.startingHandTopPercent)
        guard let verdict = PracticeHandCoach.suggestion(strength: strength, toCall: facts.toCall,
                                                         needed: facts.requiredEquityPercent,
                                                         boardCount: board.count, legal: table.legalActions)
        else { return nil }
        self.verdict = verdict
        self.strength = strength
        boardCount = board.count
        madeHand = facts.madeHand
        toCall = facts.toCall
        let frame = table.frame(after: table.replaySteps.count)
        isAllInCall = toCall > 0 && toCall == frame.stacks[0]
        let price = facts.toCall > 0
            ? PracticeDecisionFacts.callPrice(contributions: frame.committed, call: facts.toCall) : nil
        callCost = price?.cost ?? facts.toCall
        potAfterCall = price?.potAfterCall ?? facts.pot + facts.toCall
        requiredEquityPercent = facts.requiredEquityPercent
        winShare = nil
        winFollowsActions = true
        winIsSampled = false
        hasContestedSidePot = Self.hasContestedSidePot(frame, call: toCall)
        hasPendingOpponentCall = frame.streetCommitted.indices.dropFirst().contains {
            !frame.folded[$0] && frame.stacks[$0] > 0 && frame.streetCommitted[$0] < facts.streetWager
        }
    }

    static func hasContestedSidePot(_ frame: PracticeTableFrame, call: Int) -> Bool {
        let capacities = frame.committed.indices.dropFirst().filter { !frame.folded[$0] }
            .map { frame.committed[$0] + frame.stacks[$0] }
        guard capacities.count > 1, let highest = capacities.max() else { return false }
        let matched = min(frame.committed[0] + call, highest)
        return capacities.contains { $0 < matched }
    }

    /// The same hint with the learner's estimated pot share. It only fills the bar
    /// and the "Why?" row: the verdict stays the beginner chart's.
    public func with(winShare: Double?, followsActions: Bool = true, sampled: Bool = false) -> PracticeHint {
        PracticeHint(verdict: verdict, strength: strength, boardCount: boardCount, toCall: toCall,
                     potAfterCall: potAfterCall, requiredEquityPercent: requiredEquityPercent,
                     winShare: winShare, winFollowsActions: followsActions, winIsSampled: sampled,
                     hasContestedSidePot: hasContestedSidePot, hasPendingOpponentCall: hasPendingOpponentCall,
                     callCost: callCost, madeHand: madeHand, isAllInCall: isAllInCall)
    }

    /// Use "1 in N" only when the call is exactly that fraction of the pot.
    public static func oneIn(callCost: Int, pot: Int) -> Int? {
        guard callCost > 0, pot > 0, pot.isMultiple(of: callCost) else { return nil }
        let denominator = pot / callCost
        return (2...10).contains(denominator) ? denominator : nil
    }
}

/// Whether the Hint is closed, open, or open with its "Why?" math, for one decision.
/// A new decision, an action, or the close button closes it.
public struct PracticeHintPanel: Equatable, Sendable {
    public enum Face: Equatable, Sendable { case closed, verdict, why }

    private var decision: String?
    private var expanded = false

    public init() {}

    /// The key of a decision: the same hand and the same number of actions so far.
    public static func decision(_ table: PracticeTableState) -> String {
        "\(table.handID)#\(table.events.count)"
    }

    public func face(at decision: String) -> Face {
        guard self.decision == decision else { return .closed }
        return expanded ? .why : .verdict
    }

    public mutating func show(at decision: String) {
        self.decision = decision
        expanded = false
    }

    /// "Why?" opens the math; "Hide" folds it back. Does nothing while closed.
    public mutating func toggleWhy() {
        guard decision != nil else { return }
        expanded.toggle()
    }

    /// The close button and every action, Raise's amount picker included.
    public mutating func dismiss() {
        decision = nil
        expanded = false
    }
}
