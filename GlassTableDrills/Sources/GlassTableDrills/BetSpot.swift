// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import GlassTableEngine

/// A priced decision point: pot (before villain's bet) and villain's bet, in bb.
public struct BetSpot: Equatable {
    public let pot: Int
    public let bet: Int
    /// Players who already called the bet before you (D53's third pot-odds step); their
    /// chips are in the pot you are priced against.
    public let callers: Int
    public init(pot: Int, bet: Int, callers: Int = 0) { self.pot = pot; self.bet = bet; self.callers = callers }

    /// Equity needed to call, in percent. Engine's `pot` param includes the bet.
    public var requiredPct: Double {
        requiredEquity(toCall: Double(bet), pot: Double(pot + bet + callers * bet)) * 100
    }
    /// Minimum defense frequency, in percent.
    public var mdfPct: Double { mdf(bet: Double(bet), pot: Double(pot)) * 100 }
}

/// Deterministic priced spots. Same (baseSeed, index) → same spot.
public enum BetSpotGenerator {
    static let pots = [6, 8, 10, 12, 15, 20, 24, 30]
    static let fractions = [0.33, 0.5, 0.75, 1.0, 1.5]  // decisions.md §A sizing menu

    /// Later steps' sizes (D53): the first step's menu plus a quarter, two thirds and double.
    static let stepFractions = [0.25, 0.33, 0.5, 0.66, 0.75, 1.0, 1.5, 2.0]

    public static func spot(baseSeed: UInt64, index: Int, level: DrillLevel = .learn) -> BetSpot {
        // Later steps draw from their own stream; the first step's is frozen.
        var rng = SplitMix64(seed: baseSeed
            &+ (level > .learn ? UInt64(level.rawValue) &* 0xD1B5_4A32_D192_ED03 : 0)
            &+ UInt64(bitPattern: Int64(index)) &* 0x9E37_79B9_7F4A_7C15)
        let pot = pots.randomElement(using: &rng)!
        let f = (level > .learn ? stepFractions : fractions).randomElement(using: &rng)!
        // The third step is multiway: one player has already called the bet.
        return BetSpot(pot: pot, bet: max(1, Int((f * Double(pot)).rounded())), callers: level == .sharp ? 1 : 0)
    }
}

/// Shared reveal for the two percent-estimate drills (팟 오즈, MDF).
public struct PercentReveal: Equatable {
    public let band: GradeBand
    public let answerPct: Int
    public let correctPct: Double
    public let whyText: String
}

/// Up to one decimal for amounts that are not percentages: big blinds, chips, points.
/// A loss gets a real minus sign, the one the worked examples and the results use.
public func decimalText(_ x: Double) -> String {
    let size = abs(x)
    let digits = abs(size - size.rounded()) < 0.05 ? "\(Int(size.rounded()))" : String(format: "%.1f", size)
    return x < 0 && digits != "0" ? "−" + digits : digits
}

/// Whole-number percent for UI copy: "67" for 66.7 (D74).
public func pctText(_ x: Double) -> String {
    WholePercent.text(x)
}

/// The share a chart actually holds, which can sit beside its nominal "about 15" when
/// whole classes at the edge put a chart slightly off its target. Whole number (D74).
public func exactPctText(_ x: Double) -> String {
    WholePercent.text(x)
}

public func gradePotOdds(estimatePct: Int, spot: BetSpot,
                         language: LearningLanguage = .korean) -> PercentReveal {
    let correct = spot.requiredPct
    // A caller already in (the third step) puts their chips in the pot too.
    let calls = spot.callers + 1
    let times = calls == 1 ? "" : " × \(calls)"
    let whole = spot.pot + spot.bet * (calls + 1)
    return PercentReveal(
        band: gradeEstimate(user: Double(estimatePct), correct: correct,
                            closeWithin: 7.5, spotOnWithin: 2.5),
        answerPct: estimatePct, correctPct: correct,
        whyText: language.text(
            "팟 \(spot.pot) + 벳 \(spot.bet) + 콜 \(spot.bet)\(times) = \(whole)\n"
            + "콜 \(spot.bet) ÷ 전체 팟 \(whole) = \(pctText(correct))%",
            "Pot \(spot.pot) + bet \(spot.bet) + \(calls == 1 ? "call" : "calls") \(spot.bet)\(times) = \(whole)\n"
            + "Call \(spot.bet) ÷ whole pot \(whole) = \(pctText(correct))%"))
}

public func gradeMDF(estimatePct: Int, spot: BetSpot,
                     language: LearningLanguage = .korean) -> PercentReveal {
    let correct = spot.mdfPct
    return PercentReveal(
        band: gradeEstimate(user: Double(estimatePct), correct: correct,
                            closeWithin: 7.5, spotOnWithin: 2.5),
        answerPct: estimatePct, correctPct: correct,
        // The formula alone is an assertion. What's missing for a beginner is *whose*
        // price this is: alpha = 100 − MDF is exactly villain's bluff break-even, so the
        // second sentence derives the first and is always true (no rounding branch).
        whyText: language.text(
            "팟 \(spot.pot) ÷ (팟 \(spot.pot) + 벳 \(spot.bet)) = \(pctText(correct))%\n"
            + "상대는 벳 \(KO.instrumental("\(spot.bet)")) 팟 \(KO.object("\(spot.pot)")) 노려요.\n"
            + "\(WholePercent.complementText(correct))% 넘게 폴드하면 블러프가 이득이에요.\n"
            + "그래서 최소 \(pctText(correct))%는 방어해요.",
            "Pot \(spot.pot) ÷ (pot \(spot.pot) + bet \(spot.bet)) = \(pctText(correct))%\n"
            + "They bet \(spot.bet) to win \(spot.pot).\n"
            + "Fold more than \(WholePercent.complementText(correct))% and bluffs profit.\n"
            + "So defend at least \(pctText(correct))%."))
}
