// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import GlassTableEngine

/// Whose seven cards a best-five row reads, for its count line and the why sentence.
public enum BestFiveOwner: Equatable, Sendable {
    case learner
    case opponent
    /// A named seat at the free table ("토마스", "Tom").
    case seat(korean: String, english: String)

    public func title(in language: LearningLanguage) -> String {
        switch self {
        case .learner: language.text("내 패", "Your hand")
        case .opponent: language.text("상대 패", "Opponent's hand")
        case let .seat(korean, english): language.text(korean, english)
        }
    }

    /// "내 K 투 페어", "토마스의 A"
    var koreanPossessive: String {
        switch self {
        case .learner: "내"
        case .opponent: "상대"
        case let .seat(korean, _): korean + "의"
        }
    }

    /// A seat at the free table, called by its name.
    var isNamed: Bool {
        if case .seat = self { return true }
        return false
    }

    /// "나는", "토마스는"
    var koreanTopic: String {
        switch self {
        case .learner: "나는"
        case .opponent: "상대는"
        case let .seat(korean, _): KO.topic(korean)
        }
    }

    /// "You have", "Tom has"
    var englishHas: String {
        switch self {
        case .learner: "You have"
        case .opponent: "They have"
        case let .seat(_, english): english + " has"
        }
    }

    func englishPossessive(capitalized: Bool) -> String {
        switch self {
        case .learner: capitalized ? "Your" : "your"
        case .opponent: capitalized ? "Their" : "their"
        case let .seat(_, english): english + "'s"
        }
    }
}

/// One player's seven cards read as the five that play.
public struct BestFiveHand: Equatable {
    public let owner: BestFiveOwner
    public let hole: [Card]
    public let board: [Card]
    /// The five that play, in the order hands are compared.
    public let used: [Card]
    /// Cards whose rank broke a tie between two same-name hands (a kicker, or the
    /// second pair). Empty when the hand names differ or the pot is split.
    public let deciding: [Card]
    public let brief: HandBrief

    public var seven: [Card] { hole + board }
    public var unused: [Card] { seven.filter { !used.contains($0) } }
    public var holeCardsUsed: Int { used.filter(hole.contains).count }
    public var boardCardsUsed: Int { used.count - holeCardsUsed }

    public func name(in language: LearningLanguage) -> String { DrillTerms.hand(brief, in: language) }

    /// "내 카드 2장 · 공용 카드 3장" / "2 of your cards · 3 shared cards"
    public func countLine(in language: LearningLanguage) -> String {
        let mine = holeCardsUsed, shared = boardCardsUsed
        if language == .english {
            return "\(mine) of \(owner.englishPossessive(capitalized: false)) cards · \(DrillTerms.count(shared, " shared cards"))"
        }
        return "\(owner.koreanPossessive) 카드 \(mine)장 · 공용 카드 \(shared)장"
    }
}

/// Two players' best fives side by side, for the explanation shown after an answer
/// is locked in. Pure data: which five of seven each player uses, the card that
/// decided a same-name contest, and the sentence under the rows.
public struct BestFivePair: Equatable {
    public let first: BestFiveHand
    public let second: BestFiveHand
    /// 0 when the first hand wins, 1 when the second does, 2 for a split pot.
    public let winner: Int
    /// Both players' best five is the board itself.
    public let boardPlays: Bool

    public var rows: [BestFiveHand] { [first, second] }

    /// The lesson reading: the learner's hand first, the opponent's second.
    public init(_ spot: ShowdownSpot) {
        self.init(first: spot.hero, firstOwner: .learner,
                  second: spot.villain, secondOwner: .opponent, board: spot.board)
    }

    public init(first: [Card], firstOwner: BestFiveOwner,
                second: [Card], secondOwner: BestFiveOwner, board: [Card]) {
        precondition(first.count == 2 && second.count == 2 && board.count == 5)
        let spot = ShowdownSpot(hero: first, villain: second, board: board)
        let winner = compareHands(hero: first + board, villain: second + board)
        let boardPlays = showdownBoardPlays(spot)
        // Board cards first, so a hole card that only repeats a board rank is not
        // counted as used: the evaluator keeps the first of equal fives it meets.
        let boardFive = bestFiveCards(board)
        let firstFive = boardPlays ? boardFive : bestFiveCards(board + first)
        let secondFive = boardPlays ? boardFive : bestFiveCards(board + second)
        var firstDeciding: [Card] = [], secondDeciding: [Card] = []
        if winner != 2, spot.heroBest == spot.villainBest,
           let i = decidingIndex(firstFive, secondFive) {
            firstDeciding = firstFive.filter { $0.rank == firstFive[i].rank }
            secondDeciding = secondFive.filter { $0.rank == secondFive[i].rank }
        }
        self.first = BestFiveHand(owner: firstOwner, hole: first, board: board, used: firstFive,
                                  deciding: firstDeciding, brief: spot.heroBest)
        self.second = BestFiveHand(owner: secondOwner, hole: second, board: board, used: secondFive,
                                   deciding: secondDeciding, brief: spot.villainBest)
        self.winner = winner
        self.boardPlays = boardPlays
    }

    /// The line under the rows. A win or a tie with hole cards reads exactly as the
    /// reveal does; a board that plays says plainly that the pot is split.
    public func why(in language: LearningLanguage) -> String {
        if boardPlays {
            let addressesLearner = first.owner == .learner || second.owner == .learner
            return language.text("둘 다 공용 카드 다섯 장을 써서 팟을 나눠요.",
                                 addressesLearner ? "You both play the board and split the pot."
                                                  : "Both play the board and split the pot.")
        }
        if winner == 2 {
            return showdownTieWhy(ShowdownSpot(hero: first.hole, villain: second.hole, board: first.board),
                                  language: language)
        }
        let (win, lose) = winner == 0 ? (first, second) : (second, first)
        return showdownWhy(winner: win.brief, loser: lose.brief,
                           winFive: win.used, loseFive: lose.used,
                           winnerSide: win.owner, loserSide: lose.owner, language: language)
    }
}

/// What settled a showdown between two hands of the same name, short enough for a headline.
public enum ShowdownDecider: Equatable, Sendable {
    case kicker(String)
    case secondPair(String)
    case fullHousePair(String)
    case flushCard(String)

    /// The result's headline; `winner` is a rival's name, or nil for the learner. What decided
    /// it is always in the winner's own hand, so it is told as theirs, without the term "kicker".
    public func headline(winner: String?, in language: LearningLanguage) -> String {
        let whose = winner.map { "\($0)'s" } ?? "Your"
        switch self {
        case let .kicker(rank), let .flushCard(rank):
            return language.text("\(winner.map { "\($0)의" } ?? "내") \(KO.subject(rank)) 더 높아서 이겼어요",
                                 "\(whose) higher \(rank) won it")
        case let .secondPair(rank), let .fullHousePair(rank):
            return language.text("\(winner.map { KO.subject($0) + " " } ?? "")더 높은 \(rank) 페어로 이겼어요",
                                 "\(whose) pair of \(rank)s won it")
        }
    }
}

extension BestFivePair {
    /// Nil for a split pot and for hands with different names. All five cards make a flush, so
    /// the card that settles it is part of the hand, not a kicker.
    public var decider: ShowdownDecider? {
        guard winner != 2 else { return nil }
        let win = winner == 0 ? first : second
        guard let card = win.deciding.first, let index = win.used.firstIndex(of: card) else { return nil }
        let rank = rankLabel(card.rank)
        switch win.brief.category {
        case 2 where index < 4: return .secondPair(rank)
        case 5: return .flushCard(rank)
        case 6: return .fullHousePair(rank)
        default: return .kicker(rank)
        }
    }
}

extension PracticeTableReview {
    /// What settled the showdown, when the best hand it beat has the same name.
    public var showdownDecider: ShowdownDecider? { closestHands?.decider }

    /// A pair beat a lower pair, a flush a lower flush. The seats name only the kind of hand, so
    /// there both read the same.
    public var showdownKindsMatch: Bool {
        closestHands.map { $0.first.brief.category == $0.second.brief.category } ?? false
    }

    /// Nobody could improve on the five shared cards, so they split the pot.
    public var boardPlays: Bool { closestHands?.boardPlays ?? false }

    /// The main pot's winning hand, then the one that came closest to it.
    private var closestHands: BestFivePair? {
        guard let seats = bestFiveShowdownPair, let boardCards = Card.parse(board.joined()),
              let win = Card.parse(holeCards[seats.winner].joined()), win.count == 2,
              let lose = Card.parse(holeCards[seats.rival].joined()), lose.count == 2 else { return nil }
        return BestFivePair(first: win, firstOwner: .learner,
                            second: lose, secondOwner: .opponent, board: boardCards)
    }

    /// The main pot's winner and whoever came closest to beating them, for the
    /// best-five comparison in the hand review. In a split the learner comes first.
    /// Nil unless the hand reached a showdown on a full board.
    public var bestFiveShowdownPair: (winner: Int, rival: Int)? {
        guard board.count == 5, let boardCards = Card.parse(board.joined()),
              let main = pots.filter({ $0.eligibleSeats.count > 1 })
                  .max(by: { $0.eligibleSeats.count < $1.eligibleSeats.count }),
              let first = main.winners.min() else { return nil }
        func seven(_ seat: Int) -> [Card]? {
            guard holeCards.indices.contains(seat), let hole = Card.parse(holeCards[seat].joined()),
                  hole.count == 2 else { return nil }
            return hole + boardCards
        }
        if main.winners.count > 1 {
            let others = main.winners.filter { $0 != first }.sorted()
            return (first, others[0])
        }
        // Strongest first; equal hands keep the lower seat, so the learner leads a tie.
        let rivals = main.eligibleSeats.filter { $0 != first }.sorted()
        var best: Int?
        for seat in rivals {
            guard let mine = seven(seat) else { continue }
            if let current = best, let theirs = seven(current),
               compareHands(hero: mine, villain: theirs) != 0 { continue }
            best = seat
        }
        guard let rival = best, seven(first) != nil else { return nil }
        return (first, rival)
    }
}
