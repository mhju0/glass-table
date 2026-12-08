// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import GlassTableEngine

/// A read-only comparison for a completed showdown between the learner and one opponent.
public struct RiverReplayComparison: Equatable {
    public let original: BestFivePair
    public let alternate: BestFivePair

    public init?(_ review: PracticeTableReview) {
        let contested = review.pots.filter { $0.eligibleSeats.count > 1 }
        let seats = Set(contested.flatMap(\.eligibleSeats))
        guard seats.count == 2, seats.contains(0), let opponent = seats.first(where: { $0 != 0 }),
              review.holeCards.indices.contains(opponent),
              let board = Card.parse(review.board.joined()), board.count == 5,
              let hero = Card.parse(review.holeCards[0].joined()), hero.count == 2,
              let villain = Card.parse(review.holeCards[opponent].joined()), villain.count == 2,
              let holes = Card.parse(review.holeCards.joined().joined()) else { return nil }

        let dealt = board + holes
        let excluded = Set(dealt)
        guard excluded.count == dealt.count else { return nil }

        let result = compareHands(hero: hero + board, villain: villain + board)
        let winners = result == 2 ? seats : Set([result == 0 ? 0 : opponent])
        guard contested.allSatisfy({ Set($0.winners) == winners }) else { return nil }

        let turn = Array(board.prefix(4))
        var split: Card?
        var alternateRiver: Card?
        for river in Deck.all where !excluded.contains(river) {
            let next = compareHands(hero: hero + turn + [river], villain: villain + turn + [river])
            guard next != result else { continue }
            // Prefer an outright winner change. A newly split pot also demonstrates a change.
            if next == 2 {
                split = split ?? river
            } else {
                alternateRiver = river
                break
            }
        }
        guard let river = alternateRiver ?? split else { return nil }
        original = BestFivePair(first: hero, firstOwner: .learner, second: villain,
                                secondOwner: .opponent, board: board)
        alternate = BestFivePair(first: hero, firstOwner: .learner, second: villain,
                                 secondOwner: .opponent, board: turn + [river])
    }
}
