// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import GlassTableEngine

/// One 쇼다운 spot: two hands on a complete five-card board. "Who wins?"
///
/// The root node of the whole curriculum. Everything downstream assumes the user can
/// read a board, and an honest beginner often can't — counterfeited two pair and a
/// board that plays are the classic misreads, so the generator seeks them out.
public struct ShowdownSpot: Equatable {
    public let hero: [Card]      // 2
    public let villain: [Card]   // 2
    public let board: [Card]     // 5

    public init(hero: [Card], villain: [Card], board: [Card]) {
        self.hero = hero; self.villain = villain; self.board = board
    }

    /// Beginner-facing summaries, for display only. `HandBrief` is deliberately lossy
    /// (category + defining rank), so it must never decide the winner: two different
    /// two-pair hands can share a category and top rank and still not be a chop.
    public var heroBest: HandBrief { bestHand(hero + board) }
    public var villainBest: HandBrief { bestHand(villain + board) }

    /// 0 = hero wins, 1 = villain wins, 2 = chop.
    ///
    /// Decided by the engine's exact equity on a complete board, which is a single
    /// enumerated trial (`forEachCombination(choose: 0)` runs the body once). That
    /// routes through the same full 7-card evaluator the equity core is
    /// correctness-proven against, instead of re-deriving comparison logic here.
    public var winner: Int {
        let r = exactEquityHeadsUp(hero: hero, villain: villain, board: board)
        if r.ties == 1 { return 2 }
        return r.wins == 1 ? 0 : 1
    }
}

public enum ShowdownSpotGenerator {
    #if DEBUG
    /// Screenshot and UI-test hook, set once at launch from `GT_DEMO_SHOWDOWN_SPOT`.
    /// It replaces every generated spot, so the question, its reveal and a restored
    /// answer all read the same cards. Debug builds only.
    nonisolated(unsafe) public static var demoSpot: ShowdownSpot?
    #endif

    public static func spot(baseSeed: UInt64, index: Int, level: DrillLevel = .learn) -> ShowdownSpot {
        #if DEBUG
        if let demoSpot { return demoSpot }
        #endif
        guard level > .learn else {
            var rng = SplitMix64(seed: baseSeed
                &+ UInt64(bitPattern: Int64(index)) &* 0x9E37_79B9_7F4A_7C15)
            var deck = Deck.all
            deck.shuffle(using: &rng)
            return ShowdownSpot(hero: Array(deck[0..<2]),
                                villain: Array(deck[2..<4]),
                                board: Array(deck[4..<9]))
        }
        // Later steps redeal from their own stream until the spot is one the step
        // promises (D53): the hand type never decides it, so a card has to.
        var attempt: UInt64 = 0
        while true {
            var rng = SplitMix64(seed: baseSeed
                &+ UInt64(level.rawValue) &* 0xD1B5_4A32_D192_ED03
                &+ UInt64(bitPattern: Int64(index)) &* 0x9E37_79B9_7F4A_7C15
                &+ attempt)
            var deck = Deck.all
            deck.shuffle(using: &rng)
            let spot = ShowdownSpot(hero: Array(deck[0..<2]),
                                    villain: Array(deck[2..<4]),
                                    board: Array(deck[4..<9]))
            if spot.heroBest.category == spot.villainBest.category {
                let tie = spot.winner == 2
                if level == .apply, !tie { return spot }
                if level == .sharp, tie || boardPlaysForOne(spot) { return spot }
            }
            attempt += 1
        }
    }

    /// Whether one player's best five is all board cards.
    private static func boardPlaysForOne(_ spot: ShowdownSpot) -> Bool {
        [spot.hero, spot.villain].contains { hole in
            !bestFiveCards(hole + spot.board).contains(where: hole.contains)
        }
    }
}

public struct ShowdownReveal: Equatable {
    public let band: GradeBand
    public let answer: Int
    public let winner: Int
    public let heroName: String
    public let villainName: String
    public let whyText: String
}

// Hand naming reuses the shipped `handName` in Reveal.swift — the outs reveal and the
// showdown drill must never name the same hand two different ways.

public func gradeShowdown(answer: Int, spot: ShowdownSpot,
                          language: LearningLanguage = .korean) -> ShowdownReveal {
    let w = spot.winner
    let hName = DrillTerms.hand(spot.heroBest, in: language)
    let vName = DrillTerms.hand(spot.villainBest, in: language)
    let why: String
    switch w {
    case 0: why = showdownWhy(winner: spot.heroBest, loser: spot.villainBest, spot: spot, heroWon: true, language: language)
    case 1: why = showdownWhy(winner: spot.villainBest, loser: spot.heroBest, spot: spot, heroWon: false, language: language)
    default: why = showdownTieWhy(spot, language: language)
    }
    return ShowdownReveal(band: answer == w ? .spotOn : .off,
                          answer: answer, winner: w,
                          heroName: hName, villainName: vName, whyText: why)
}

/// A tie means the two exact best-five strengths match. It does not necessarily
/// mean the board plays: two players can use different hole cards to make the same
/// straight, flush, or kicked hand.
func showdownTieWhy(_ spot: ShowdownSpot, language: LearningLanguage = .korean) -> String {
    let t = language.text
    let tie = showdownBoardPlays(spot)
        ? t("공용 카드 다섯 장이 가장 강해서 비겨요.", "The five shared cards are best: a tie.")
        : t("두 사람이 만든 패의 세기가 같아서 비겨요.", "Both hands are equally strong: a tie.")
    return tie + "\n" + t("완성한 패는 둘 다 \(KO.copula(handName(spot.heroBest)))",
                          "Both players make \(DrillTerms.handWithArticle(spot.heroBest, in: .english)).")
}

/// `HandBrief` omits kickers, so identifying a board-play tie also compares the
/// ranks in the exact five cards selected by the evaluator.
func showdownBoardPlays(_ spot: ShowdownSpot) -> Bool {
    let boardFive = bestFiveCards(spot.board)
    let boardBrief = bestHandOfAny(boardFive)
    let boardRanks = boardFive.map(\.rank).sorted(by: >)

    func matchesBoard(_ cards: [Card]) -> Bool {
        let five = bestFiveCards(cards)
        return bestHandOfAny(five) == boardBrief
            && five.map(\.rank).sorted(by: >) == boardRanks
    }

    return matchesBoard(spot.hero + spot.board)
        && matchesBoard(spot.villain + spot.board)
}

/// When both hands share a name — two players on the same trips, say — "3 트리플이 3
/// 트리플을 이겨요" is true and useless. The card that decided it — a kicker, the second
/// pair of two pair, or the pair of a full house — is what the sentence has to name.
func showdownWhy(winner: HandBrief, loser: HandBrief, spot: ShowdownSpot, heroWon: Bool,
                 language: LearningLanguage = .korean) -> String {
    showdownWhy(winner: winner, loser: loser,
                winFive: bestFiveCards((heroWon ? spot.hero : spot.villain) + spot.board),
                loseFive: bestFiveCards((heroWon ? spot.villain : spot.hero) + spot.board),
                winnerSide: heroWon ? .learner : .opponent,
                loserSide: heroWon ? .opponent : .learner, language: language)
}

func showdownWhy(winner winnerHand: HandBrief, loser loserHand: HandBrief, winFive: [Card], loseFive: [Card],
                 winnerSide: BestFiveOwner, loserSide: BestFiveOwner,
                 language: LearningLanguage) -> String {
    let t = language.text
    let mine = t(winnerSide.koreanPossessive, winnerSide.englishPossessive(capitalized: true))
    let theirs = t(loserSide.koreanPossessive, loserSide.englishPossessive(capitalized: false))
    let category = winnerHand.category
    guard category == loserHand.category else {
        // The two rows name both hands in full, so the sentence says which kind beats which.
        let win = DrillTerms.handKind(winnerHand, in: language), lose = DrillTerms.handKind(loserHand, in: language)
        guard winnerSide.isNamed || loserSide.isNamed else {
            return t("\(mine) \(KO.subject(win)) \(theirs) \(KO.object(lose)) 이겨요.", "\(mine) \(win) beats \(theirs) \(lose).")
        }
        // Two names make that sentence too long for one line, so each hand gets its own.
        return t("\(mine) \(KO.subject(win)) 이겨요.", "\(mine) \(win) wins.") + "\n"
            + t("\(loserSide.koreanTopic) \(KO.copula(lose))", "\(loserSide.englishHas) \(DrillTerms.handKindHeld(loserHand)).")
    }
    func higherCard(_ w: String, _ l: String) -> String {
        t("\(mine) \(KO.subject(w)) \(theirs) \(l)보다 높아요.", "\(mine) \(w) beats \(theirs) \(l).")
    }
    func higherPair(_ w: String, _ l: String) -> String {
        t("\(mine) \(w) 페어가 \(theirs) \(l) 페어를 이겨요.", "\(mine) pair of \(w)s beats \(theirs) pair of \(l)s.")
    }
    func higherSet(_ w: String, _ l: String, _ ko: String, _ en: String) -> String {
        t("\(mine) \(w) \(ko) 장이 \(theirs) \(l) \(ko) 장을 이겨요.", "\(mine) \(en) \(w)s beat \(theirs) \(en) \(l)s.")
    }
    let w = rankLabel(winnerHand.topRank), l = rankLabel(loserHand.topRank)
    guard w == l else {
        // The lower hand names the kind: against a royal flush it is a plain straight flush.
        let both = t("둘 다 \(KO.copula(DrillTerms.handKind(loserHand, in: .korean)))",
                     "Both have \(DrillTerms.handKindHeld(loserHand)).") + "\n"
        switch category {
        case 0: return both + higherCard(w, l)
        case 1, 2: return both + higherPair(w, l)
        case 3, 6: return both + higherSet(w, l, "세", "three")
        case 7: return both + higherSet(w, l, "네", "four")
        default: return both + t("\(mine) \(w) 하이가 \(theirs) \(l) 하이를 이겨요.", "\(mine) \(w)-high beats \(theirs) \(l)-high.")
        }
    }
    // The shared part is named the way the comparison reads ("two pair, Js up", "a full
    // house of 5s"), not with the hand-name label used elsewhere.
    let both = t("둘 다 \(KO.copula(handName(winnerHand)))",
                 category == 2 ? "Both have two pair, \(w)s up."
                    : category == 6 ? "Both have a full house of \(w)s."
                    : "Both have \(DrillTerms.handWithArticle(winnerHand, in: .english)).")
    guard let i = decidingIndex(winFive, loseFive) else { return both }
    let a = rankLabel(winFive[i].rank), b = rankLabel(loseFive[i].rank)
    // Same name, so the top group matched: positions 2-3 of two pair are the second
    // pair and 3-4 of a full house its pair. Only a leftover card is a kicker, and a
    // flush leaves none.
    if category == 2, i < 4 {
        return "\(both)\n" + t("두 번째 페어가 승부를 갈랐어요.", "The second pair decides it.") + "\n" + higherPair(a, b)
    }
    if category == 6 {
        return "\(both)\n" + t("풀하우스의 페어가 승부를 갈랐어요.", "The pair decides it.") + "\n" + higherPair(a, b)
    }
    return "\(both)\n" + (category == 5
        ? t("높은 카드부터 차례로 비교해요.", "Compare the cards from the top down.")
        : t("키커가 승부를 갈랐어요.", "The kicker decides it.")) + "\n" + higherCard(a, b)
}

/// The first position where two best fives differ in rank. `bestFiveCards` lists
/// cards in the order hands are compared (bigger groups first, then rank), so this is
/// the rank that decided it; sorting high to low would pit a pair against a kicker.
func decidingIndex(_ a: [Card], _ b: [Card]) -> Int? {
    a.indices.first { $0 < b.count && a[$0].rank != b[$0].rank }
}

/// Rank as the app prints it on a card face ("10", "Q"), not the parse letter.
func rankLabel(_ r: Int) -> String {
    ["2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K", "A"][r - 2]
}
