// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import GlassTableEngine

// MARK: - 히트 프리퀀시

/// A board plus a named opening range: *what share of that range has a pair or better?*
///
/// The range is always one the app can print — a seat's RFI chart — so the reveal can
/// show the exact 169 cells the number came from. That is the transparency claim the
/// whole product rests on, applied to a postflop question.
public struct HitFrequencySpot: Equatable {
    public let seat: Position
    public let board: [Card]

    public init(seat: Position, board: [Card]) {
        self.seat = seat; self.board = board
    }

    public var range: HandRange { RFIChart.range(for: seat) }
    public var distribution: RangeOnBoard { rangeOnBoard(range, board: board) }
    public var texture: BoardTexture { boardTexture(board) }

    /// Graded on pair-or-better, not on `hitRate` — a draw is not a made hand, and the
    /// number that drives a bet is the made one (spec §1).
    public var pairOrBetterPct: Double { distribution.pairOrBetter * 100 }
}

public enum HitFrequencySpotGenerator {
    public static func spot(baseSeed: UInt64, index: Int, level: DrillLevel = .learn) -> HitFrequencySpot {
        var rng = SplitMix64(seed: baseSeed
            &+ UInt64(bitPattern: Int64(index)) &* 0x9E37_79B9_7F4A_7C15)
        var deck = Deck.all
        deck.shuffle(using: &rng)
        return HitFrequencySpot(seat: RFIChart.seats.randomElement(using: &rng)!,
                                board: Array(deck[0..<3]))
    }
}

public func gradeHitFrequency(estimate: Estimate, spot: HitFrequencySpot,
                              language: LearningLanguage = .korean) -> EstimateReveal {
    // One pass over the range's combos, not two: `pairOrBetterPct` is a reading off
    // this same distribution, and building it twice was half the cost of grading.
    let d = spot.distribution
    let correct = d.pairOrBetter * 100
    // What the bar below leaves for "no pair" is what the two sentences leave (D74).
    let withDraws = 100 - (d.wholeShares[.air] ?? 0)
    return EstimateReveal(
        // Wider than the equity bands: this is a distribution read, not a calculation,
        // and nobody counts 1326 combos in their head.
        band: gradeEstimate(user: estimate.point, correct: correct,
                            closeWithin: 12, spotOnWithin: 5),
        estimate: estimate, correct: correct,
        intervalAnswer: estimate.answer(truth: correct),
        whyText: language.text(
            "콤보의 \(pctText(correct))%가 페어 이상이에요.\n"
            + "드로우까지 치면 \(withDraws)%예요.\n"
            + "이 보드에서 \(spot.seat.rawValue) 오픈 콤보는 \(d.liveCombos)개예요.\n보드: \(spot.texture.summary)",
            "\(pctText(correct))% of combos have a pair or better.\n"
            + "With draws, it is \(withDraws)%.\n"
            + "\(spot.seat.rawValue) has \(d.liveCombos) opening combos here.\nBoard: \(DrillTerms.board(spot.texture, in: language))"))
}

// MARK: - 레인지 어드밴티지

/// Two ranges on one board: *whose range does this flop favour?*
///
/// The opener holds a seat's RFI chart; the caller holds an archetype's calling band,
/// so both sides are declared and printable — the same construction R3 grades reads
/// against.
public struct RangeAdvantageSpot: Equatable {
    public let openerSeat: Position
    public let callerSeat: Position
    public let caller: Archetype
    public let board: [Card]

    public init(openerSeat: Position, callerSeat: Position, caller: Archetype,
                board: [Card]) {
        self.openerSeat = openerSeat; self.callerSeat = callerSeat
        self.caller = caller; self.board = board
    }

    public var openerRange: HandRange { RFIChart.range(for: openerSeat) }
    public var callerRange: HandRange { caller.callRange(from: callerSeat) }

    /// The opener's share of the pot at showdown. Sampled — see `rangeEquity`.
    public var openerEquityPct: Double {
        rangeEquity(hero: openerRange, villain: callerRange, board: board) * 100
    }

    public var texture: BoardTexture { boardTexture(board) }
}

public enum RangeAdvantageSpotGenerator {
    public static func spot(baseSeed: UInt64, index: Int, level: DrillLevel = .learn) -> RangeAdvantageSpot {
        var rng = SplitMix64(seed: baseSeed
            &+ UInt64(bitPattern: Int64(index)) &* 0x9E37_79B9_7F4A_7C15)
        var deck = Deck.all
        deck.shuffle(using: &rng)
        // The caller has to act after the opener, so the opener cannot be the last
        // seat that opens. Picking the opener freely and falling back to a fixed seat
        // was wrong in exactly that case: an SB open has nobody behind it but the big
        // blind, and the fallback handed back a seat that acts *earlier*.
        let openers = RFIChart.seats.filter { seat in
            RFIChart.seats.contains {
                $0.playersBehind(preflop: true) < seat.playersBehind(preflop: true)
            }
        }
        let opener = openers.randomElement(using: &rng)!
        let caller = RFIChart.seats.filter {
            $0.playersBehind(preflop: true) < opener.playersBehind(preflop: true)
        }.randomElement(using: &rng)!
        return RangeAdvantageSpot(openerSeat: opener, callerSeat: caller,
                                  caller: Archetype.allCases.randomElement(using: &rng)!,
                                  board: Array(deck[0..<3]))
    }
}

/// `openerEquityPct` may be passed in when the caller already computed it off the main
/// thread — the sampling is milliseconds in release but over a second in debug, so the
/// UI computes it ahead of the tap rather than during it.
public func gradeRangeAdvantage(estimate: Estimate, spot: RangeAdvantageSpot,
                                openerEquityPct: Double? = nil,
                                language: LearningLanguage = .korean) -> EstimateReveal {
    let correct = openerEquityPct ?? spot.openerEquityPct
    let o = rangeOnBoard(spot.openerRange, board: spot.board)
    let c = rangeOnBoard(spot.callerRange, board: spot.board)
    let gap = widestGap(opener: o, caller: c)
    let share = pctText(correct)
    let who = correct > 52
        ? language.text("오프너가 \(share)%로 앞서요.", "The opener leads with \(share)%.")
        : correct < 48
        ? language.text("콜러가 앞서요. 오프너는 \(share)%예요.", "The caller leads. The opener has \(share)%.")
        : language.text("오프너가 \(share)%예요. 거의 반반이에요.", "The opener has \(share)%, nearly even.")
    return EstimateReveal(
        band: gradeEstimate(user: estimate.point, correct: correct,
                            closeWithin: 10, spotOnWithin: 4),
        estimate: estimate, correct: correct,
        intervalAnswer: estimate.answer(truth: correct),
        whyText: [who,
                  language.text("보드: ", "Board: ") + DrillTerms.board(spot.texture, in: language),
                  language.text("차이가 가장 큰 패: ", "Biggest gap: ") + DrillTerms.madeHandInSentence(gap, in: language),
                  language.text("오프너 ", "Opener ") + "\(pctText(o.share(gap) * 100))% · "
                    + language.text("콜러 ", "caller ") + "\(pctText(c.share(gap) * 100))%",
                  language.text("8,000회 표본으로 추정했어요.", "Estimated from 8,000 samples.")]
            .joined(separator: "\n"))
}

/// The bucket the two ranges differ on **most**, rather than always two-pair-plus.
///
/// Hardcoding 투 페어 이상 produced headlines like "2.7% 대 0%" on boards where the real
/// story was top pair 24% against nothing — comparing two near-zero numbers and calling
/// it the lesson.
func widestGap(opener: RangeOnBoard, caller: RangeOnBoard) -> MadeHand {
    MadeHand.allCases.max {
        abs(opener.share($0) - caller.share($0)) < abs(opener.share($1) - caller.share($1))
    } ?? .strong
}
