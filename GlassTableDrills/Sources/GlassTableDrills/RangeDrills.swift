// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import GlassTableEngine

// MARK: - 레인지 표기법

/// "22+, ATs+" → how many combos is that?
///
/// Only the combo count is asked, not the percentage. Counting combos is mental
/// arithmetic a player actually does at the table (6 per pair, 4 suited, 12 offsuit);
/// converting to a percentage means dividing by 1326, which nobody does in their head
/// and which would make an "exact answer" drill a calculator test.
public struct RangeNotationSpot: Equatable {
    public let notation: String
    public let range: HandRange

    public init(notation: String, range: HandRange) {
        self.notation = notation; self.range = range
    }

    public var comboCount: Int { Int(range.comboCount) }
}

public enum RangeNotationSpotGenerator {
    /// Built from templates rather than a fixed list, so the drill never runs out.
    public static func spot(baseSeed: UInt64, index: Int, level: DrillLevel = .learn) -> RangeNotationSpot {
        var rng = SplitMix64(seed: baseSeed
            &+ (level > .learn ? UInt64(level.rawValue) &* 0xD1B5_4A32_D192_ED03 : 0)
            &+ UInt64(bitPattern: Int64(index)) &* 0x9E37_79B9_7F4A_7C15)
        let tokens = level > .learn ? laterTokens(using: &rng) : learnTokens(using: &rng)
        let notation = tokens.joined(separator: ", ")
        // The generator only emits forms the parser accepts, so a throw here would be
        // a bug rather than bad input — fall back to a known-good spot instead of
        // shipping a crash.
        let range = (try? RangeNotation.parse(notation)) ?? HandRange([HandClass.all[0]])
        return RangeNotationSpot(notation: notation, range: range)
    }

    /// The first step's one or two parts, frozen by `LearnSpotGoldenTests`.
    private static func learnTokens(using rng: inout SplitMix64) -> [String] {
        let r = HandClass.rankChars

        var tokens: [String] = []
        switch Int.random(in: 0..<4, using: &rng) {
        case 0:   // a pair and better
            tokens = ["\(r[Int.random(in: 4...11, using: &rng)])" .duplicated() + "+"]
        case 1:   // suited group off one high card
            let hi = Int.random(in: 11...12, using: &rng)
            let lo = Int.random(in: 6...(hi - 2), using: &rng)
            tokens = ["\(r[hi])\(r[lo])s+"]
        case 2:   // one pair group plus one suited class
            let p = Int.random(in: 6...10, using: &rng)
            let hi = Int.random(in: 10...12, using: &rng)
            let lo = Int.random(in: 5...(hi - 1), using: &rng)
            tokens = ["\(r[p])".duplicated() + "+", "\(r[hi])\(r[lo])s"]
        default:  // two explicit classes, one suited one offsuit
            let hi = Int.random(in: 8...12, using: &rng)
            let lo = Int.random(in: 3...(hi - 1), using: &rng)
            tokens = ["\(r[hi])\(r[lo])s", "\(r[hi])\(r[lo])o"]
        }
        return tokens
    }

    /// Later steps (D53): three or four parts, a pair part, a same-suit run, a
    /// different-suit part and sometimes one more same-suit hand. Each non-pair part has
    /// its own high card, so no hand is counted twice.
    private static func laterTokens(using rng: inout SplitMix64) -> [String] {
        let r = HandClass.rankChars
        let highs = [12, 11, 10].shuffled(using: &rng)   // A, K, Q
        let pair = Int.random(in: 2...10, using: &rng)
        var tokens = ["\(r[pair])".duplicated() + (Bool.random(using: &rng) ? "+" : "")]
        let suitedLow = Int.random(in: 3...(highs[0] - 2), using: &rng)
        tokens.append("\(r[highs[0]])\(r[suitedLow])s+")
        let offLow = Int.random(in: 5...(highs[1] - 1), using: &rng)
        tokens.append("\(r[highs[1]])\(r[offLow])o" + (offLow < highs[1] - 1 && Bool.random(using: &rng) ? "+" : ""))
        if Bool.random(using: &rng) {
            tokens.append("\(r[highs[2]])\(r[Int.random(in: 3...(highs[2] - 1), using: &rng)])s")
        }
        return tokens
    }
}

private extension String {
    func duplicated() -> String { self + self }
}

public struct RangeNotationReveal: Equatable {
    public let band: GradeBand
    public let estimate: Int
    public let count: Int
    public let whyText: String
}

public func gradeRangeNotation(estimate: Int, spot: RangeNotationSpot,
                               language: LearningLanguage = .korean) -> RangeNotationReveal {
    let parts = spot.range.classes.map { "\($0.description) \($0.comboCount)" }
    let sum = parts.count > 1 ? parts.joined(separator: " + ") + "\n" : ""
    return RangeNotationReveal(
        band: estimate == spot.comboCount ? .spotOn : .off,
        estimate: estimate, count: spot.comboCount,
        whyText: language.text(
            "모두 \(spot.comboCount)콤보예요.\n\(sum)페어 6개, 같은 무늬 4개, 다른 무늬 12개예요.",
            "\(DrillTerms.count(spot.comboCount, " combos")) in all.\n\(sum)Pair 6, same suit 4, different suits 12."))
}

// MARK: - RFI 차트

/// A hand and a seat: do you open, or fold?
public struct RFISpot: Equatable {
    public let hand: [Card]
    public let seat: Position

    public init(hand: [Card], seat: Position) {
        self.hand = hand; self.seat = seat
    }

    public var handClass: HandClass { HandClass(hand)! }
    public var opens: Bool { RFIChart.opens(hand, from: seat) }
}

public enum RFISpotGenerator {
    public static func spot(baseSeed: UInt64, index: Int, level: DrillLevel = .learn) -> RFISpot {
        if level > .learn { return laterStep(baseSeed: baseSeed, index: index, level: level) }
        var attempt = 0
        while true {
            var rng = SplitMix64(seed: baseSeed
                &+ UInt64(bitPattern: Int64(index)) &* 0x9E37_79B9_7F4A_7C15
                &+ UInt64(attempt))
            let deck = Deck.all.shuffled(using: &rng)
            let hand = Array(deck[0..<2])
            let seat = RFIChart.seats.randomElement(using: &rng)!
            let spot = RFISpot(hand: hand, seat: seat)
            // Skip the hands where the answer is obvious from a glance — the top and
            // bottom of the chart teach nothing. Keep spots near the seat's boundary,
            // which is where the chart actually has to be known.
            let score = Chen.score(spot.handClass)
            if (2.0...12.0).contains(score) || attempt > 40 { return spot }
            attempt += 1
        }
    }

    /// Later steps deal from their own stream (D53). The second keeps hands within 1.5
    /// Chen points of the seat's edge. The third asks which seat first opens the hand,
    /// so its seat is that one (the button's chart when none does), and it keeps hands
    /// whose answer is not a glance: opened late, or just short of either end.
    private static func laterStep(baseSeed: UInt64, index: Int, level: DrillLevel) -> RFISpot {
        var attempt: UInt64 = 0
        while true {
            var rng = SplitMix64(seed: baseSeed
                &+ UInt64(level.rawValue) &* 0xD1B5_4A32_D192_ED03
                &+ UInt64(bitPattern: Int64(index)) &* 0x9E37_79B9_7F4A_7C15
                &+ attempt)
            attempt += 1
            let deck = Deck.all.shuffled(using: &rng)
            let hand = Array(deck[0..<2])
            let seat = RFIChart.seats.randomElement(using: &rng)!
            let score = Chen.score(HandClass(hand)!)
            if level == .apply {
                if abs(score - RFIChart.cutoffScore(for: seat)) <= 1.5 { return RFISpot(hand: hand, seat: seat) }
                continue
            }
            let near = switch RFIChart.group(of: hand) {
            case .bySeat: true
            case .always: score <= RFIChart.cutoffScore(for: .utg) + 1.5
            case .fold: score >= RFIChart.cutoffScore(for: .btn) - 1.5
            }
            if near { return RFISpot(hand: hand, seat: RFIChart.earliestSeatOpening(hand) ?? .btn) }
        }
    }
}

/// The third RFI step's question: from which seat does this hand first open? Answers
/// are seats in order of action, then "no seat". The small blind is never first: the
/// button opens every hand it does, so it is not offered.
public enum RFIFirstSeat {
    public static let answers: [Position?] = [.utg, .utg1, .lj, .hj, .co, .btn, nil]

    /// The index in `answers` of the hand's first opening seat.
    public static func answer(for hand: [Card]) -> Int {
        answers.firstIndex(of: RFIChart.earliestSeatOpening(hand)) ?? answers.count - 1
    }

    /// Four neighbouring answers in seat order, one of them right; where the window
    /// sits around the answer comes from the seed.
    public static func choices(answer: Int, seed: UInt64) -> [Int] {
        var rng = SplitMix64(seed: seed)
        let start = Int.random(in: max(0, answer - 3)...min(answer, answers.count - 4), using: &rng)
        return Array(start..<(start + 4))
    }

    public static func label(_ answer: Int, in language: LearningLanguage) -> String {
        guard answers.indices.contains(answer), let seat = answers[answer] else {
            return language.text("오픈하는 자리 없음", "No seat")
        }
        return seat.rawValue
    }
}

public struct RFIFirstSeatReveal: Equatable {
    public let band: GradeBand
    public let answer: Int
    public let correct: Int
    public let whyText: String
}

public func gradeRFIFirstSeat(answer: Int, spot: RFISpot,
                              language: LearningLanguage = .korean) -> RFIFirstSeatReveal {
    let t = language.text
    let hand = spot.handClass.description
    let correct = RFIFirstSeat.answer(for: spot.hand)
    func pct(_ seat: Position) -> String { pctText(RFIChart.openPercent[seat] ?? 0) }
    var why: [String]
    if let first = RFIFirstSeat.answers[correct] {
        why = [RFIChart.onlySeatOpening(spot.hand) == nil
                ? t("\(KO.topic(hand)) \(first.rawValue)부터 오픈해요.", "\(hand) opens from \(first.rawValue).")
                : t("\(KO.topic(hand)) \(first.rawValue)만 오픈해요.", "Only \(first.rawValue) opens \(hand)."),
               t("\(KO.topic(first.rawValue)) 상위 약 \(pct(first))%를 오픈해요.",
                 "\(first.rawValue) opens about \(pct(first))% of hands.")]
        if correct > 0, let before = RFIFirstSeat.answers[correct - 1] {
            why.append(t("바로 앞 \(KO.topic(before.rawValue)) 약 \(pct(before))%만 오픈해요.",
                         "Just before it, \(before.rawValue) opens about \(pct(before))%."))
        }
    } else {
        why = [t("\(KO.topic(hand)) 어느 자리에서도 오픈하지 않아요.", "No seat opens \(hand)."),
               t("가장 넓은 BTN도 상위 약 \(pct(.btn))%까지예요.", "The widest, BTN, opens about \(pct(.btn))%.")]
    }
    why += startingHandScoreLines(spot.handClass, language: language)
    return RFIFirstSeatReveal(band: answer == correct ? .spotOn : .off,
                              answer: answer, correct: correct, whyText: why.joined(separator: "\n"))
}

/// The hand's score and how it adds up, one line each. It comes last: the chart settles
/// the answer, the score only helps to remember it.
private func startingHandScoreLines(_ hand: HandClass, language: LearningLanguage) -> [String] {
    let sum = DrillTerms.chen(hand, in: language)
    let score = sum.components(separatedBy: "= ").last ?? ""
    return [language.text("시작 패 점수는 \(score)점이에요.", "Its starting-hand score is \(score)."), sum]
}

extension RFISpot {
    /// The result in everyday words: which seats open the hand, then what that means at the
    /// learner's own seat. A seat has the name that the question gives it.
    public func openingWords(in language: LearningLanguage) -> (title: String, detail: String) {
        let t = language.text
        switch RFIChart.group(of: hand) {
        case .always:
            return (t("항상 오픈하는 패", "Always open"),
                    t("어느 자리든 이 패로 오픈해요.", "Every seat opens with this hand."))
        case .fold:
            return (t("항상 폴드하는 패", "Always fold"),
                    t("어느 자리도 이 패로 오픈하지 않아요.", "No seat opens with this hand."))
        case .bySeat:
            let openers = RFIChart.seats.filter { RFIChart.opens(hand, from: $0) }
            let first = openers[0].nameInSentence(in: language)
            // The small blind acts after the button and still folds the last few of its hands.
            let who = openers.count == 1
                ? t("\(first)만 오픈해요.", "Only \(first) opens it.")
                : t("\(first)부터 오픈해요.",
                    first.prefix(1).uppercased() + first.dropFirst() + " is the first to open it.")
            let own = opens
                ? t("내 자리(\(seat.rawValue))에서는 오픈해요.", "From your seat (\(seat.rawValue)), open.")
                : t("내 자리(\(seat.rawValue))에서는 폴드해요.", "From your seat (\(seat.rawValue)), fold.")
            return (t("자리에 따라 오픈하는 패", "Open from some seats"), who + "\n" + own)
        }
    }
}

public struct RFIReveal: Equatable {
    public let band: GradeBand
    public let userOpens: Bool
    public let correctOpens: Bool
    public let whyText: String
}

public func gradeRFI(userOpens: Bool, spot: RFISpot,
                     language: LearningLanguage = .korean) -> RFIReveal {
    let t = language.text
    let hand = spot.handClass.description, seat = spot.seat.rawValue
    let pct = RFIChart.openPercent[spot.seat] ?? 0
    let exact = exactPctText(RFIChart.range(for: spot.seat).percent)
    var why: [String]
    if spot.opens {
        why = [t("\(KO.topic(hand)) \(seat) 레인지 안에 있어요.", "\(hand) is inside the \(seat) range.")]
    } else if let only = RFIChart.onlySeatOpening(spot.hand) {
        why = [t("\(KO.topic(hand)) \(only.rawValue)만 오픈해요.", "Only \(only.rawValue) opens \(hand).")]
    } else if let earliest = RFIChart.earliestSeatOpening(spot.hand) {
        why = [t("\(KO.topic(hand)) \(earliest.rawValue)부터 오픈해요.", "\(hand) opens from \(earliest.rawValue).")]
    } else {
        why = [t("\(KO.topic(hand)) 어느 자리에서도 오픈하지 않아요.", "No seat opens \(hand).")]
    }
    why.append(t("\(KO.topic(seat)) 상위 약 \(Int(pct))%를 오픈해요.", "\(seat) opens about \(Int(pct))% of hands."))
    // Whole numbers (D74): the chart's own share is named only when it rounds differently.
    if exact != String(Int(pct)) {
        why.append(t("이 차트에서는 \(exact)%예요.", "In this chart it is \(exact)%."))
    }
    why += startingHandScoreLines(spot.handClass, language: language)
    return RFIReveal(band: userOpens == spot.opens ? .spotOn : .off,
                     userOpens: userOpens, correctOpens: spot.opens, whyText: why.joined(separator: "\n"))
}
