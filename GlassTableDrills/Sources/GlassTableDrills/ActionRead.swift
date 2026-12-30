// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import GlassTableEngine

// MARK: - 액션 리드

/// A seat opens, the flop comes, and the archetype bets or checks. *Of the range that
/// took that action, what share has a pair or better?*
///
/// 히트 프리퀀시 asked that question of a whole range; this asks it of the part an
/// action leaves standing. The lesson is the shape change, not the number — a bet
/// slides the mass right, and how far right depends on who bet.
public struct ActionReadSpot: Equatable {
    public let villainSeat: Position
    public let villain: Archetype
    public let board: [Card]          // 3 — the c-bet spot, cleanest and most common
    public let action: PostflopAction

    public init(villainSeat: Position, villain: Archetype, board: [Card],
                action: PostflopAction) {
        self.villainSeat = villainSeat; self.villain = villain
        self.board = board; self.action = action
    }

    /// What he opened with — the same stated-premise construction as EV 손실.
    public var range: HandRange { villain.raiseRange(from: villainSeat) }
    public var policy: PostflopPolicy { villain.postflop }
    public var texture: BoardTexture { boardTexture(board) }

    /// The "before" bar.
    public var full: RangeOnBoard { rangeOnBoard(range, board: board) }
    /// The "after" bar — what the action leaves standing.
    public var acted: ActionRange { policy.narrowed(range, board: board, after: action) }

    public var pairOrBetterPct: Double { acted.distribution.pairOrBetter * 100 }

    /// "플랍에서 팟의 75%를 벳" / "플랍에서 체크".
    public func actionLine(in language: LearningLanguage) -> String {
        switch action {
        case .bet: return language.text("플랍에서 팟의 \(pctText(policy.betFraction * 100))%를 벳",
                                        "Bets \(pctText(policy.betFraction * 100))% of the pot on the flop")
        case .check: return language.text("플랍에서 체크", "Checks on the flop")
        }
    }

    /// The model is a premise of the exercise, not something one action identifies.
    public func gradingAssumption(in language: LearningLanguage) -> String {
        language.text("상대 스타일 · \(villain.beginnerTitle(in: language))",
                      "Opponent style · \(villain.beginnerTitle(in: language))")
    }

    public func policyAssumption(in language: LearningLanguage) -> String {
        language.text("\(action.rawValue)하는 패: \(actedBucketList(in: language))",
                      "\(action == .bet ? "Bets" : "Checks") with: \(actedBucketList(in: language, inSentence: true))")
    }

    /// The kinds of hand that are really left after the action. On some boards the rule names a kind
    /// that no hand in the range has made: on a paired board every pair in the hand is two pair.
    public func leftBucketList(in language: LearningLanguage, after acted: ActionRange, inSentence: Bool = false) -> String {
        guard !leavesEveryKind(acted) else { return actedBucketList(in: language, inSentence: inSentence) }
        let list = MadeHand.allCases.filter { acted.distribution.share($0) > 0 }
            .map { DrillTerms.madeHandInSentence($0, in: language) }
            .joined(separator: ", ")
        return inSentence ? list : list.prefix(1).uppercased() + list.dropFirst()
    }

    fileprivate func leavesEveryKind(_ acted: ActionRange) -> Bool {
        MadeHand.allCases.allSatisfy { acted.distribution.share($0) > 0 }
    }

    /// Everyone shares a pair that lies on the board, so it is not one of theirs.
    public func pairedBoardNote(in language: LearningLanguage) -> String? {
        texture.isPaired ? language.text("보드에 깔린 페어는 세지 않아요.", "The board's own pair doesn't count.") : nil
    }

    /// True when the action rules nothing out, so naming all five groups would say nothing.
    var actsWithEverything: Bool { policy.buckets(after: action).count == MadeHand.allCases.count }

    /// The policy row for this action, in bucket order: what the reveal and the
    /// walkthrough print so the number is checkable against the rule that made it.
    /// `inSentence` keeps the first English group lower case too, for use in prose.
    public func actedBucketList(in language: LearningLanguage, inSentence: Bool = false) -> String {
        let list = actsWithEverything ? language.text("모든 종류의 패", "every kind of hand")
            : MadeHand.allCases.filter { policy.buckets(after: action).contains($0) }
            .map { DrillTerms.madeHandInSentence($0, in: language) }
            .joined(separator: ", ")
        return inSentence ? list : list.prefix(1).uppercased() + list.dropFirst()
    }
}

/// What an action did to a range, in the whole percents the bars print. Pairs and strong hands can
/// move in opposite directions: a player who bets without weak pairs leaves fewer pairs and more
/// strong hands. Then no single word is true, and both numbers are shown instead.
struct ActionShift {
    enum Verdict { case stronger, weaker, unchanged, mixed }
    let pairs: (before: Int, after: Int)
    let strong: (before: Int, after: Int)
    let verdict: Verdict

    init(from full: RangeOnBoard, to acted: RangeOnBoard) {
        func strongShare(_ d: RangeOnBoard) -> Double { d.share(.topPair) + d.share(.strong) }
        func whole(_ d: RangeOnBoard, _ kinds: [MadeHand]) -> Int { kinds.reduce(0) { $0 + (d.wholeShares[$1] ?? 0) } }
        let pairKinds: [MadeHand] = [.weakPair, .topPair, .strong], strongKinds: [MadeHand] = [.topPair, .strong]
        pairs = (whole(full, pairKinds), whole(acted, pairKinds))
        strong = (whole(full, strongKinds), whole(acted, strongKinds))
        let barely = pairs.before == pairs.after && strong.before == strong.after
            || abs(acted.pairOrBetter - full.pairOrBetter) <= 0.01 && abs(strongShare(acted) - strongShare(full)) <= 0.01
        verdict = barely ? .unchanged
            : pairs.after > pairs.before && strong.after > strong.before ? .stronger
            : pairs.after < pairs.before && strong.after < strong.before ? .weaker
            : .mixed
    }
}

public enum ActionReadSpotGenerator {
    public static func spot(baseSeed: UInt64, index: Int, level: DrillLevel = .learn) -> ActionReadSpot {
        var attempt = 0
        while true {
            var rng = SplitMix64(seed: baseSeed
                &+ UInt64(bitPattern: Int64(index)) &* 0x9E37_79B9_7F4A_7C15
                &+ UInt64(attempt))
            var deck = Deck.all
            deck.shuffle(using: &rng)
            let spot = ActionReadSpot(
                villainSeat: RFIChart.seats.randomElement(using: &rng)!,
                villain: Archetype.allCases.randomElement(using: &rng)!,
                board: Array(deck[0..<3]),
                action: PostflopAction.allCases.randomElement(using: &rng)!)
            // Spec §4.1: an estimation drill needs something to estimate. A
            // deterministic table makes some pairs certain — Nit-벳 and Station-벳 are
            // always 100%, LAG-체크 is exactly 약한 페어 — and 매니악-체크 is an empty
            // set. Those tells are taught in the walkthrough and named in every
            // reveal; they are not gradeable questions, so reseed past them.
            // Narrowed once per attempt. Asking the spot for the percentage and then
            // for the combo count walked the whole range twice on every rejection.
            let acted = spot.acted
            let pct = acted.distribution.pairOrBetter * 100
            if acted.combos > 0 && pct <= 99.5 && pct >= 0.5 {
                return spot
            }
            attempt += 1
        }
    }
}

/// The action-read answer choices at each step (D53). The first step's are
/// `BeginnerQuestionChoices.percentages`. Later steps put them closer: three choices
/// ten points apart at the second, four six points apart at the third. Every wrong
/// choice is outside the five-point spot-on band, so only one is right.
public enum ActionReadChoices {
    public static func values(answer: Double, seed: UInt64, level: DrillLevel) -> [Double] {
        guard level > .learn else { return BeginnerQuestionChoices.percentages(answer: answer, seed: seed) }
        let truth = min(100, max(0, Int(answer.rounded())))
        let gap = level == .sharp ? 6 : 10
        let wrong = level == .sharp ? 3 : 2
        let below = (1...wrong).map { truth - $0 * gap }.filter { $0 >= 0 }
        let above = (1...wrong).map { truth + $0 * gap }.filter { $0 <= 100 }
        var rng = SplitMix64(seed: seed)
        let lower = Int.random(in: max(0, wrong - above.count)...min(wrong, below.count), using: &rng)
        return ([truth] + below.prefix(lower) + above.prefix(wrong - lower))
            .shuffled(using: &rng).map(Double.init)
    }
}

public func gradeActionRead(estimate: Estimate, spot: ActionReadSpot,
                            language: LearningLanguage = .korean) -> EstimateReveal {
    // `acted` narrows the whole range combo by combo, so it is taken once and read
    // from — `pairOrBetterPct` would have narrowed it a second time for one number.
    let a = spot.acted, full = spot.full
    let correct = a.distribution.pairOrBetter * 100
    let fullPct = full.pairOrBetter * 100
    let t = language.text
    let after = pctText(correct), before = pctText(fullPct)
    let bet = spot.action == .bet
    let action = spot.action.rawValue
    let shares = after == before
        ? t("페어 이상은 \(after)%로 그대로예요.", "Pair or better stayed at \(after)%.")
        : correct > fullPct
        ? t("페어 이상은 \(before)%에서 \(after)%로 늘었어요.", "Pair or better rose from \(before)% to \(after)%.")
        : t("페어 이상은 \(before)%에서 \(after)%로 줄었어요.", "Pair or better fell from \(before)% to \(after)%.")
    // Which way the action moved the range is the sentence worth remembering; the
    // percentages are its evidence. Without one direction the two percentages are the sentence.
    let shift = ActionShift(from: full, to: a.distribution)
    let direction: [String]
    switch shift.verdict {
    case .stronger:
        direction = [shares, t("\(KO.subject(action)) 레인지를 강한 쪽으로 좁혔어요.", "The \(bet ? "bet" : "check") made their range stronger.")]
    case .weaker:
        direction = [shares, t("\(KO.subject(action)) 레인지를 약한 쪽으로 좁혔어요.", "The \(bet ? "bet" : "check") made their range weaker.")]
    case .unchanged:
        direction = [shares, t("\(KO.topic(action)) 레인지를 거의 바꾸지 않았어요.", "The \(bet ? "bet" : "check") barely changed their range.")]
    case .mixed:
        func moved(_ share: (before: Int, after: Int)) -> String {
            share.after == share.before ? "stayed at \(share.after)%"
                : "\(share.after > share.before ? "rose" : "fell") from \(share.before)% to \(share.after)%"
        }
        func moved(_ share: (before: Int, after: Int), flat: String, changed: String) -> String {
            share.after == share.before ? "\(share.after)%로 그대로\(flat)"
                : "\(share.before)%에서 \(share.after)%로 \(share.after > share.before ? "늘었" : "줄었")\(changed)"
        }
        direction = [t("페어 이상은 \(moved(shift.pairs, flat: "지만", changed: "지만")) "
                       + "탑 페어 이상은 \(moved(shift.strong, flat: "예요.", changed: "어요."))",
                       "Pair or better \(moved(shift.pairs)); top pair or better \(moved(shift.strong)).")]
    }
    let left = spot.leavesEveryKind(a)
        ? t("\(spot.actedBucketList(in: .korean))가 남아요.", "\(spot.actedBucketList(in: .english)) is still possible.")
        : t("\(action)한 뒤에는 이런 패가 남아요.", "Hands left after the \(bet ? "bet" : "check"):")
            + "\n" + spot.leftBucketList(in: language, after: a, inSentence: true)
    return EstimateReveal(
        // 히트 프리퀀시's bands: the same kind of distribution read, one step later.
        band: gradeEstimate(user: estimate.point, correct: correct,
                            closeWithin: 12, spotOnWithin: 5),
        estimate: estimate, correct: correct,
        intervalAnswer: estimate.answer(truth: correct),
        whyText: (direction + [spot.pairedBoardNote(in: language), left].compactMap { $0 }).joined(separator: "\n"))
}
