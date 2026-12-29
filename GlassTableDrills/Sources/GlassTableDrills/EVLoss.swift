// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import GlassTableEngine

// MARK: - the grading model

/// One option at a decision point, and what it is worth in big blinds.
public struct DecisionOption: Equatable, Sendable {
    public let label: String
    public let ev: Double

    public init(label: String, ev: Double) { self.label = label; self.ev = ev }
}

/// What a choice cost, rather than whether it was the choice.
///
/// Not `Sendable`: `GradeBand` is not, and nothing crosses an isolation boundary with
/// a grade. Claiming it would only add to the warning pile `Beat` already carries.
public struct EVLossGrade: Equatable {
    public let chosen: DecisionOption
    public let best: DecisionOption
    /// `best.ev − chosen.ev`, so it is never negative and the best option scores 0.
    public let loss: Double
    public let band: GradeBand
}

/// `decisions.md` §D: absolute big blinds, PokerSnowie's scale, so a learner reading
/// that tool or GTO Wizard sees the same numbers mean the same thing.
///
/// It is also the model's weakest joint. 0.5bb given up in a 6bb pot is a far worse
/// decision than 0.5bb given up in a 30bb pot, and an absolute threshold cannot tell
/// them apart. Kept as decided; the spec (§2, §7) records it as the thing to retune
/// from real answers rather than from taste.
public func evLossBand(bb loss: Double) -> GradeBand {
    if loss <= 0.5 { return .spotOn }
    if loss <= 2.0 { return .close }
    return .off
}

extension GradeBand {
    /// The band an answer counts as. Only the best choice is right: a choice that gave
    /// up value inside the `.spotOn` tolerance is a near miss, and a near miss is wrong.
    /// Stored answers keep the graded band, so saved answers still regrade to it.
    public func counted(evLoss: Double?) -> GradeBand {
        self == .spotOn && (evLoss ?? 0) > 0 ? .close : self
    }
}

/// Human label for an EV loss. Exact and near-best choices share the graded `.spotOn`
/// band, but the words stay honest about whether another option was better.
public func evLossLabel(loss: Double, language: LearningLanguage = .korean) -> String {
    if loss <= 0 { return language.text("최선", "Best choice") }
    switch evLossBand(bb: loss) {
    case .spotOn: return language.text("거의 최선", "Near best")
    case .close:  return language.text("부정확", "Could improve")
    case .off:    return language.text("실수", "Costly choice")
    }
}

/// Grades a choice among priced options. `chosen` is an index into `options`.
public func gradeByEVLoss(chosen: Int, options: [DecisionOption]) -> EVLossGrade {
    precondition(options.indices.contains(chosen), "chosen must index options")
    let best = options.max { $0.ev < $1.ev }!
    let mine = options[chosen]
    // Clamped at zero: floating-point subtraction of two equal EVs can land at -1e-17,
    // and a negative "loss" would read as the user beating the best line.
    let loss = max(0, best.ev - mine.ev)
    return EVLossGrade(chosen: mine, best: best, loss: loss, band: evLossBand(bb: loss))
}

/// Mean big blinds given up per EV-graded answer in the log. `nil` until there is one —
/// an empty readout is honest, a 0.0bb one would claim perfection (decisions.md §D asks
/// for a rolling progress signal; a per-hand mean is the only one that stays comparable
/// as the bounded log rolls).
public func meanEVLoss(in state: ProgressState) -> Double? {
    let losses = state.answers.compactMap(\.evLoss)
    guard !losses.isEmpty else { return nil }
    return losses.reduce(0, +) / Double(losses.count)
}

/// "1.4" / "0" / "-2.25" → the same shape `pctText` gives, so bb and % read alike.
public func bbText(_ x: Double) -> String {
    // −0.04 would print as "-0" otherwise, which reads as a signed zero.
    abs(x) < 0.05 ? "0" : decimalText(x)
}

// MARK: - 「EV 손실」

/// A river call, priced, against a **stated** range.
///
/// The screen names the opponent's range and the number is computed against exactly
/// that. The app does not claim to know what he bets — narrowing a preflop range by a
/// postflop action is the bot's job (S3), and faking it here would bias every spot
/// toward calling. The question is not "what does he have" but "given this range, what
/// is this call worth".
///
/// River, because an exact hand-versus-range equity costs 571ms on a flop, 24ms on a
/// turn and **1ms** on a river (measured, release). It is also where the lesson is
/// cleanest: no draws left, so the decision is only "am I ahead often enough".
public struct EVLossSpot: Equatable {
    public let hero: [Card]
    public let board: [Card]          // 5 — the river
    public let villainSeat: Position
    public let villain: Archetype
    public let pot: Int               // before villain's bet, bb
    public let bet: Int
    /// Exact, against `villainRange`. Stored rather than recomputed so grading and the
    /// reveal cannot drift apart, the same shape `CallFoldSpot` uses.
    public let equityPct: Double

    public init(hero: [Card], board: [Card], villainSeat: Position, villain: Archetype,
                pot: Int, bet: Int, equityPct: Double) {
        self.hero = hero; self.board = board
        self.villainSeat = villainSeat; self.villain = villain
        self.pot = pot; self.bet = bet; self.equityPct = equityPct
    }

    /// What he opened with. Printable, which is the point.
    public var villainRange: HandRange { villain.raiseRange(from: villainSeat) }
    public var rangeLabel: String { "\(villainSeat.rawValue) 오픈 · \(villain.beginnerTitle(in: .korean))" }

    public func rangeLabel(in language: LearningLanguage) -> String {
        language.text(rangeLabel, "\(villainSeat.rawValue) opens · \(villain.beginnerTitle(in: language))")
    }

    public var requiredPct: Double {
        requiredEquity(toCall: Double(bet), pot: Double(pot + bet)) * 100
    }

    /// Calling wins `pot + bet` and loses `bet` — the engine's formula, not a second
    /// copy of it.
    public var callEVbb: Double {
        callEV(equity: equityPct / 100, toCall: Double(bet), pot: Double(pot + bet))
    }

    /// Folding is worth exactly nothing, always. Money already in the pot is not
    /// hero's any more, which is the whole reason EV is measured from here forward.
    public var options: [DecisionOption] {
        [DecisionOption(label: "폴드", ev: 0),
         DecisionOption(label: "콜", ev: callEVbb)]
    }

    public func options(in language: LearningLanguage) -> [DecisionOption] {
        [DecisionOption(label: language.text("폴드", "Fold"), ev: 0),
         DecisionOption(label: language.text("콜", "Call"), ev: callEVbb)]
    }
    public static let foldIndex = 0
    public static let callIndex = 1
}

public enum EVLossSpotGenerator {
    public static func spot(baseSeed: UInt64, index: Int, level: DrillLevel = .learn) -> EVLossSpot {
        var attempt = 0
        while true {
            var rng = SplitMix64(seed: baseSeed
                &+ UInt64(bitPattern: Int64(index)) &* 0x9E37_79B9_7F4A_7C15
                &+ UInt64(attempt))
            var deck = Deck.all
            deck.shuffle(using: &rng)
            let hero = Array(deck[0..<2])
            let board = Array(deck[2..<7])
            let seat = RFIChart.seats.randomElement(using: &rng)!
            let villain = Archetype.allCases.randomElement(using: &rng)!
            let range = villain.raiseRange(from: seat)
            let equity = equityVsRange(hero: hero,
                                       villainCombos: range.combos(removing: board),
                                       board: board) * 100
            // Same valve as CallFoldSpotGenerator: a stone-cold nut or total air is not
            // a decision. Marginal spots are deliberately *not* preferred — if every
            // spot were close, every answer would score 최선 and the bands would never
            // move (spec §3.3).
            if equity >= 5 && equity <= 95 {
                let pot = BetSpotGenerator.pots.randomElement(using: &rng)!
                let f = BetSpotGenerator.fractions.randomElement(using: &rng)!
                return EVLossSpot(hero: hero, board: board, villainSeat: seat,
                                  villain: villain, pot: pot,
                                  bet: max(1, Int((f * Double(pot)).rounded())),
                                  equityPct: equity)
            }
            attempt += 1
        }
    }
}

public struct EVLossReveal: Equatable {
    public let band: GradeBand
    public let grade: EVLossGrade
    public let equityPct: Double
    public let requiredPct: Double
    public let callEVbb: Double
    public let whyText: String
}

public func gradeEVLoss(userCalls: Bool, spot: EVLossSpot,
                        language: LearningLanguage = .korean) -> EVLossReveal {
    let grade = gradeByEVLoss(chosen: userCalls ? EVLossSpot.callIndex : EVLossSpot.foldIndex,
                              options: spot.options(in: language))
    // Phrased off `chosen` when nothing was lost and off `best` otherwise, so the
    // sentence is true even in the measure-zero case where both options price the same.
    let verdict = language == .english
        ? (grade.loss <= 0
            ? "\(userCalls ? "Calling" : "Folding") was the better choice."
            : "\(userCalls ? "Folding" : "Calling") would have been better.")
        : (grade.loss <= 0
            ? "\(KO.subject(grade.chosen.label)) 더 나은 선택이었어요."
            : "\(KO.subject(grade.best.label)) 더 나았어요.")
    // Both EVs, always — including the one the user picked. A grade that prints only the
    // better option is asking to be taken on faith.
    return EVLossReveal(
        band: grade.band, grade: grade,
        equityPct: spot.equityPct, requiredPct: spot.requiredPct,
        callEVbb: spot.callEVbb,
        whyText: callValueSentence(spot.callEVbb, language: language) + language.text(
            "\n폴드는 언제나 0bb예요."
            + "\n내 에퀴티는 \(pctText(spot.equityPct))%, 필요 에퀴티는 \(pctText(spot.requiredPct))%예요.\n",
            "\nA fold is always worth 0bb."
            + "\nYour equity is \(pctText(spot.equityPct))%, and you need \(pctText(spot.requiredPct))%.\n")
            + verdict)
}

/// "A call earns 1.5bb on average." The average is named as a gain, a loss or nothing,
/// so no sign has to be read.
func callValueSentence(_ bb: Double, language: LearningLanguage) -> String {
    let size = bbText(abs(bb))
    if size == "0" { return language.text("콜하면 평균으로 본전이에요.", "A call breaks even on average.") }
    return language.text("콜하면 평균 \(size)bb \(bb > 0 ? "이득이에요" : "손해예요").",
                         "A call \(bb > 0 ? "earns" : "loses") \(size)bb on average.")
}
