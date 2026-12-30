// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import GlassTableEngine

/// Turn spot vs a face-up villain hand, with a price to call.
public struct CallFoldSpot: Equatable {
    public let hero: [Card]
    public let villain: [Card]
    public let board: [Card]      // 4 cards (turn)
    public let pot: Int           // before villain's bet, bb
    public let bet: Int
    public let equityPct: Double  // hero's exact equity over the remaining rivers, percent

    public var requiredPct: Double {
        requiredEquity(toCall: Double(bet), pot: Double(pot + bet)) * 100
    }
    /// The share is exactly the price, so a call and a fold are worth the same on average.
    public var breaksEven: Bool { abs(equityPct - requiredPct) < 1e-9 }

    public var correctIsCall: Bool {
        callIsProfitable(equity: equityPct / 100, toCall: Double(bet), pot: Double(pot + bet))
    }
}

/// Deterministic call/fold spots. Same (baseSeed, index) → same spot.
public enum CallFoldSpotGenerator {
    public static func spot(baseSeed: UInt64, index: Int, level: DrillLevel = .learn) -> CallFoldSpot {
        var attempt = 0
        while true {
            // The third step draws from its own stream; the second shares the first
            // step's spots and differs only in the numbers the lesson shows.
            let seed = baseSeed
                &+ (level == .sharp ? 0xD1B5_4A32_D192_ED03 &* 3 : 0)
                &+ UInt64(bitPattern: Int64(index)) &* 0x9E37_79B9_7F4A_7C15
                &+ UInt64(attempt)
            var rng = SplitMix64(seed: seed)
            let deck = Deck.all.shuffled(using: &rng)
            let hero = Array(deck[0..<2])
            let villain = Array(deck[2..<4])
            let board = Array(deck[4..<8])
            let equity = exactEquityHeadsUp(hero: hero, villain: villain, board: board).equity
            // ponytail: reject near-locks (5–95% passes most random deals, so no
            // widening valve like OutsSpotGenerator needs — reseeded retries suffice).
            if equity >= 0.05 && equity <= 0.95 {
                let pot = BetSpotGenerator.pots.randomElement(using: &rng)!
                let f = BetSpotGenerator.fractions.randomElement(using: &rng)!
                let spot = CallFoldSpot(hero: hero, villain: villain, board: board,
                                        pot: pot, bet: max(1, Int((f * Double(pot)).rounded())),
                                        equityPct: equity * 100)
                // The third step keeps only close spots, where a guess will not do.
                if level != .sharp || abs(spot.equityPct - spot.requiredPct) <= 8 { return spot }
            }
            attempt += 1
        }
    }
}

public struct CallFoldReveal: Equatable {
    public let band: GradeBand
    public let userCalls: Bool
    public let correctIsCall: Bool
    public let equityPct: Double
    public let requiredPct: Double
    public let whyText: String
}

/// The two numbers the call-or-fold lesson shows before the answer. Comparing them is
/// the skill; estimating the share is the equity lesson's job. Later steps (D53) take
/// them away: the second shows only the price, the third shows nothing.
public func callFoldLessonNumbers(spot: CallFoldSpot, language: LearningLanguage,
                                  level: DrillLevel = .learn) -> String? {
    switch level {
    case .sharp: return nil
    case .apply: return language.text("본전에 필요한 몫 \(pctText(spot.requiredPct))%",
                                      "Break-even share \(pctText(spot.requiredPct))%")
    case .learn: break
    }
    let (equity, required) = WholePercent.comparedTexts(spot.equityPct, spot.requiredPct)
    return language.text("끝까지 갔을 때 내 몫 \(equity)% · 본전에 필요한 몫 \(required)%",
                         "Your pot share \(equity)% · Break-even share \(required)%")
}

/// Binary grade: 정확 or 빗나감, no 근접 band for a two-way decision. When the call breaks
/// exactly even both answers are right, and the one the learner gave counts as the correct one.
public func gradeCallFold(userCalls: Bool, spot: CallFoldSpot,
                          language: LearningLanguage = .korean) -> CallFoldReveal {
    let correct = spot.breaksEven ? userCalls : spot.correctIsCall
    // The verdict rests on which is larger, so a close pair keeps the digit that shows it (D74).
    let (required, equity) = WholePercent.comparedTexts(spot.requiredPct, spot.equityPct)
    return CallFoldReveal(
        band: userCalls == correct ? .spotOn : .off,
        userCalls: userCalls, correctIsCall: correct,
        equityPct: spot.equityPct, requiredPct: spot.requiredPct,
        whyText: language.text(
            (spot.breaksEven ? "딱 본전이라 어느 쪽을 골라도 맞아요.\n"
                : "내 몫이 낼 몫보다 \(correct ? "커서 콜이" : "작아서 폴드가") 맞아요.\n")
            + "콜하면 전체 팟의 \(required)%를 내요.\n무승부까지 합친 내 몫은 \(equity)%예요.",
            (spot.breaksEven ? "It breaks even, so either choice is right.\n"
                : correct ? "Your share beats the price, so call.\n" : "Your share is below the price, so fold.\n")
            + "Your call is \(required)% of the final pot.\nYour share, including ties, is \(equity)%."))
}
