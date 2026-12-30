// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import GlassTableEngine

/// A point estimate plus the 90% interval the user is willing to stand behind
/// (spec §5.4). Only estimation concepts collect one.
public struct Estimate: Equatable {
    public let point: Double
    public let lo: Double
    public let hi: Double

    public init(point: Double, lo: Double, hi: Double) {
        self.point = point; self.lo = min(lo, hi); self.hi = max(lo, hi)
    }

    public func answer(truth: Double) -> IntervalAnswer {
        IntervalAnswer(point: point, lo: lo, hi: hi, truth: truth)
    }
}

// MARK: - 에퀴티 감각

/// Hand vs hand on a partial board: "what is my equity?"
///
/// The villain's hand is shown. That is a deliberate simplification of a real read —
/// equity against a *range* needs the Range primitive and belongs to R2 — but the
/// number here is exact rather than approximated, so nothing taught has to be untaught.
public struct EquitySenseSpot: Equatable {
    public let hero: [Card]
    public let villain: [Card]
    public let board: [Card]      // 3 (flop) or 4 (turn)

    public init(hero: [Card], villain: [Card], board: [Card]) {
        self.hero = hero; self.villain = villain; self.board = board
    }

    /// Exact, by full enumeration of the remaining board — no Monte Carlo, so the
    /// same spot always grades identically.
    public var equityPct: Double {
        exactEquityHeadsUp(hero: hero, villain: villain, board: board).equity * 100
    }
}

public enum EquitySenseSpotGenerator {
    public static func spot(baseSeed: UInt64, index: Int, level: DrillLevel = .learn) -> EquitySenseSpot {
        guard level > .learn else { return deal(seed: baseSeed &+ UInt64(bitPattern: Int64(index)) &* 0x9E37_79B9_7F4A_7C15) }
        // Later steps (D53) draw from their own stream and keep only close matchups,
        // between 25% and 75%, where a rough sense of "ahead" or "behind" is not enough.
        var attempt: UInt64 = 0
        while true {
            let spot = deal(seed: baseSeed &+ UInt64(level.rawValue) &* 0xD1B5_4A32_D192_ED03
                &+ UInt64(bitPattern: Int64(index)) &* 0x9E37_79B9_7F4A_7C15 &+ attempt)
            if (25...75).contains(spot.equityPct) { return spot }
            attempt += 1
        }
    }

    private static func deal(seed: UInt64) -> EquitySenseSpot {
        var rng = SplitMix64(seed: seed)
        var deck = Deck.all
        deck.shuffle(using: &rng)
        let street = Bool.random(using: &rng) ? 3 : 4
        return EquitySenseSpot(hero: Array(deck[0..<2]),
                               villain: Array(deck[2..<4]),
                               board: Array(deck[4..<(4 + street)]))
    }
}

// MARK: - EV 계산

/// "You can call `bet` into `pot` with `equityPct`. What is the EV of calling?"
///
/// The brief's headline is "EV, not equity", and every competitor *reports* EV while
/// none asks the learner to produce it. This drill is that gap.
public struct EVCallSpot: Equatable {
    public let pot: Int
    public let bet: Int
    public let equityPct: Double
    /// Shown after the answer as a distractor: one hand's result says nothing about
    /// whether the call was right. This is the outcome-bias lesson in miniature.
    public let didWin: Bool

    public init(pot: Int, bet: Int, equityPct: Double, didWin: Bool) {
        self.pot = pot; self.bet = bet; self.equityPct = equityPct; self.didWin = didWin
    }

    /// EV of calling in bb. Positive means the call makes money over many repetitions.
    public var evBB: Double {
        callEV(equity: equityPct / 100, toCall: Double(bet), pot: Double(pot + bet))
    }
    public var isProfitable: Bool { evBB > 0 }
}

public enum EVCallSpotGenerator {
    public static func spot(baseSeed: UInt64, index: Int, level: DrillLevel = .learn) -> EVCallSpot {
        // Later steps (D53) draw from their own stream and add an overbet.
        var rng = SplitMix64(seed: baseSeed
            &+ (level > .learn ? UInt64(level.rawValue) &* 0xD1B5_4A32_D192_ED03 : 0)
            &+ UInt64(bitPattern: Int64(index)) &* 0x9E37_79B9_7F4A_7C15)
        let pot = [8, 10, 12, 16, 20, 24, 30].randomElement(using: &rng)!
        let f = (level > .learn ? [0.33, 0.5, 0.75, 1.0, 1.5] : [0.33, 0.5, 0.75, 1.0]).randomElement(using: &rng)!
        let bet = max(1, Int((f * Double(pot)).rounded()))
        // Equity in whole percent, spread either side of the break-even price so the
        // answer's sign is not guessable from the sizing alone.
        let equity = Double(Int.random(in: 15...70, using: &rng))
        return EVCallSpot(pot: pot, bet: bet, equityPct: equity,
                          didWin: Double(Int.random(in: 0..<100, using: &rng)) < equity)
    }
}

// MARK: - grading

public struct EstimateReveal: Equatable {
    public let band: GradeBand
    public let estimate: Estimate
    public let correct: Double
    public let intervalAnswer: IntervalAnswer
    public let whyText: String

    /// Whether the stated 90% interval actually contained the truth — the input to
    /// the calibration readout.
    public var intervalHit: Bool { intervalAnswer.containsTruth }
}

public func gradeEquitySense(estimate: Estimate, spot: EquitySenseSpot,
                             language: LearningLanguage = .korean) -> EstimateReveal {
    let correct = spot.equityPct
    return EstimateReveal(
        band: gradeEstimate(user: estimate.point, correct: correct,
                            closeWithin: 10, spotOnWithin: 4),
        estimate: estimate, correct: correct,
        intervalAnswer: estimate.answer(truth: correct),
        whyText: language.text(
            "내 에퀴티는 \(pctText(correct))%예요.\n나올 수 있는 보드를 모두 셌어요.\n이기는 경우와 무승부 몫을 더했어요.",
            "Your equity is \(pctText(correct))%.\nWe counted every board that can come.\nWe added wins and your share of ties."))
}

public func gradeEVCall(estimate: Estimate, spot: EVCallSpot,
                        language: LearningLanguage = .korean) -> EstimateReveal {
    let correct = spot.evBB
    // Win and lose shares are one whole, so they add to exactly 100 (D74).
    let split = WholePercent.partition([spot.equityPct, 100 - spot.equityPct])
    let win = String(split[0]), lose = String(split[1])
    return EstimateReveal(
        // EV is in bb, not percent, so the bands are much tighter than the equity ones.
        band: gradeEstimate(user: estimate.point, correct: correct,
                            closeWithin: 1.5, spotOnWithin: 0.5),
        estimate: estimate, correct: correct,
        intervalAnswer: estimate.answer(truth: correct),
        whyText: callValueSentence(correct, language: language) + language.text(
            "\n\(win)%의 확률로 \(spot.pot + spot.bet)bb를 따요."
            + "\n\(lose)%의 확률로 \(spot.bet)bb를 잃어요."
            + "\n이번 한 판의 결과는 상관없어요.",
            "\nYou win \(spot.pot + spot.bet)bb \(win)% of the time."
            + "\nYou lose \(spot.bet)bb \(lose)% of the time."
            + "\nThis hand's result doesn't change that."))
}
