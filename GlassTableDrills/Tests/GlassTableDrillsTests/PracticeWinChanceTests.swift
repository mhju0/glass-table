// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import Foundation
import Testing
@testable import GlassTableDrills
import GlassTableEngine

/// Learner decisions from seeded hands, the learner calling or checking throughout.
private func decisions(seeds: Range<UInt64>, styles: [Archetype], limit: Int = .max,
                       where keep: (PracticeTableState) -> Bool = { _ in true }) throws -> [PracticeTableState] {
    var found: [PracticeTableState] = []
    for seed in seeds {
        var table = PracticeTableState(seed: seed, styles: styles)
        try table.advanceBots()
        var turn = 0
        while table.street != .finished, table.currentSeat == 0 {
            if keep(table) { found.append(table) }
            if found.count >= limit { return found }
            try table.apply(table.legalActions.contains(.call) ? .call : .check, actionID: "learner-\(turn)")
            try table.advanceBots()
            turn += 1
        }
    }
    return found
}

private func liveOpponents(_ table: PracticeTableState) -> [Int] {
    let folded = table.frame(after: table.replaySteps.count).folded
    return (1..<table.seatCount).filter { !folded[$0] }
}

private func weight(of hole: [String], in read: PracticeOpponentRead) -> Double? {
    let cards = Set(hole)
    return zip(read.range.combos, read.range.weights)
        .first { Set($0.0.map(\.description)) == cards }?.1
}

@Test func cancelledEstimateReturnsNoWinChance() throws {
    let table = try #require(decisions(seeds: 0..<8, styles: [.casual], limit: 1).first)
    #expect(PracticeWinChance(table: table, isCancelled: { true }) == nil)

    var checks = 0
    let chance = PracticeWinChance(table: table, isCancelled: {
        checks += 1
        return checks > 1
    })
    #expect(checks > 1)
    #expect(chance == nil)
}

@Test func everyOpponentsRealHandFitsTheirRead() throws {
    // The read replays each bot's own view, so the hand it really holds can never be
    // ruled out. Later hands move the button and leave uneven stacks, and the learner
    // folds, raises and goes all in, so the replay rebuilds all of that. This is the
    // only test that looks at hidden cards, to check the read.
    var checked = 0, movedButton = 0, unevenStacks = 0
    let lineups: [[Archetype]] = [[.tag, .station, .lag], [.casual, .casual, .casual],
                                  [.nit, .casual, .maniac], [.casual], [.maniac, .maniac, .maniac]]
    for (lineup, styles) in lineups.enumerated() {
        for seed in 0..<5 as Range<UInt64> {
            var table = PracticeTableState(seed: seed &* 7919 &+ UInt64(lineup), styles: styles, handID: "hand-0",
                                           startingStack: seed % 3 == 0 ? 20 : nil)
            try table.advanceBots()
            var rng = SplitMix64(seed: seed ^ 0xABCD)
            var hand = 0, turn = 0
            while hand < 6 {
                if table.street == .finished {
                    if table.isGameOver { break }
                    hand += 1
                    try table.nextHand(handID: "hand-\(hand)")
                    try table.advanceBots()
                    continue
                }
                try #require(table.currentSeat == 0)
                if table.dealer != 0 { movedButton += 1 }
                if Set(table.frame(after: 0).stacks).count > 1 { unevenStacks += 1 }
                let reads = PracticeWinChance.reads(table)
                #expect(reads.map(\.seat) == liveOpponents(table))
                for read in reads {
                    #expect(read.followsActions)
                    let real = try #require(weight(of: table.seats[read.seat].hole, in: read))
                    #expect(real > 0, "Seat \(read.seat) (\(read.style)) holds \(table.seats[read.seat].hole)")
                    checked += 1
                }
                let legal = table.legalActions
                let raise = legal.first { if case .raise = $0 { true } else { false } }
                var action: PracticeAction = legal.contains(.check) ? .check : .call
                let roll = rng.next() % 10
                if roll < 2, legal.contains(.fold) { action = .fold }
                else if roll < 4, let raise { action = raise }
                else if roll == 4, raise != nil {
                    action = .raise(to: table.seats[0].streetCommitted + table.seats[0].stack)
                }
                turn += 1
                try table.apply(action, actionID: "learner-\(hand)-\(turn)")
                try table.advanceBots()
            }
        }
    }
    #expect(checked > 200)
    #expect(movedButton > 20 && unevenStacks > 20, "The button and stacks must actually vary")
}

@Test func aFixedStyleRaiseNarrowsToItsRaiseRange() throws {
    // A tag bot that opens before the flop holds a hand from its raise range, and every
    // such hand the learner cannot see stays in.
    let spots = try decisions(seeds: 0..<200, styles: [.tag, .tag, .tag], limit: 3) { table in
        let actions = table.events.dropFirst(2)
        guard table.street == .preflop, let first = actions.first, first.seat != 0,
              case .raise = first.action else { return false }
        return actions.dropFirst().allSatisfy { $0.action == .fold || $0.seat == 0 }
    }
    #expect(!spots.isEmpty)
    for table in spots {
        let raiser = table.events[2].seat
        let read = try #require(PracticeWinChance.reads(table).first { $0.seat == raiser })
        let raiseRange = HandRange.topByChen(percent: Archetype.tag.pfr)
        for (combo, weight) in zip(read.range.combos, read.range.weights) {
            #expect(weight == (raiseRange.contains(combo) ? 1 : 0), "\(combo)")
        }
        #expect(!read.range.combos.contains { $0.contains { table.learnerHole.contains($0.description) } })
    }
}

@Test func casualWeightsEqualTheShareOfRollsThatActThatWay() throws {
    // The cuts stand for every roll: checking all thousand rolls gives the same weight.
    var compared = 0
    for table in try decisions(seeds: 0..<6, styles: [.casual, .casual, .casual]) {
        let visible = table.visibleBoard
        let unseen = Deck.all.filter { !(table.learnerHole + visible).contains($0.description) }
        let replayed = table.publicReplay { before, event in
            guard event.seat != 0, let action = event.action else { return }
            let board = Array(visible.prefix(PracticeTableState.boardCount(event.street)))
            for index in stride(from: 0, to: unseen.count - 1, by: 7) {
                let hole = [unseen[index].description, unseen[index + 1].description]
                var view = before.botView(seat: event.seat, hole: hole, board: board, roll: 0)
                var count = 0
                for roll in 0..<1000 as Range<UInt64> {
                    view.roll = roll
                    if PracticeBotPolicy.action(for: view) == action { count += 1 }
                }
                #expect(abs(PracticeWinChance.likelihood(of: action, view) - Double(count) / 1000) < 1e-9)
                compared += 1
            }
        }
        #expect(replayed)
    }
    #expect(compared > 100)
}

@Test func headsUpAfterTheFlopIsExactAgainstTheFilteredRange() throws {
    // Fixed styles weigh hands 1 or 0, so the estimate is `equityVsRange` over what is left.
    let spots = try decisions(seeds: 0..<300, styles: [.station], limit: 2) { $0.visibleBoard.count >= 3 }
    #expect(spots.count == 2)
    for table in spots {
        let chance = try #require(PracticeWinChance(table: table))
        #expect(chance.method == .exact)
        let read = try #require(chance.reads.first)
        let kept = zip(read.range.combos, read.range.weights).filter { $0.1 > 0 }.map(\.0)
        #expect(kept.count < read.range.combos.count, "The station's calls rule some hands out")
        let hero = try #require(Card.parse(table.learnerHole.joined()))
        let board = try #require(Card.parse(table.visibleBoard.joined()))
        #expect(abs(chance.share - equityVsRange(hero: hero, villainCombos: kept, board: board)) < 1e-9)
    }
}

@Test func headsUpExactAveragesTheCasualWeights() throws {
    // A casual read weighs hands between 0 and 1. Sampling that same weighted range
    // must land on the exact weighted average.
    let spots = try decisions(seeds: 0..<200, styles: [.casual], limit: 1) { table in
        table.visibleBoard.count >= 3 && Set(PracticeWinChance.reads(table).first?.range.weights ?? []).count > 2
    }
    let table = try #require(spots.first)
    let chance = try #require(PracticeWinChance(table: table))
    #expect(chance.method == .exact)
    let hero = try #require(Card.parse(table.learnerHole.joined()))
    let board = try #require(Card.parse(table.visibleBoard.joined()))
    let sampled = try #require(monteCarloEquityMultiway(hero: hero, opponents: [chance.reads[0].range],
                                                        board: board, samples: 60_000, seed: 5))
    #expect(abs(chance.share - sampled) < 0.01)
}

@Test func multiwayEstimateIsSampledAndRepeatable() throws {
    let spots = try decisions(seeds: 0..<80, styles: [.casual, .station, .lag], limit: 1) {
        liveOpponents($0).count >= 2 && $0.visibleBoard.count >= 3
    }
    let table = try #require(spots.first)
    let first = try #require(PracticeWinChance(table: table))
    let again = try #require(PracticeWinChance(table: table))
    #expect(first.method == .sampled(samples: PracticeWinChance.samples))
    #expect(first == again)
    #expect((0...1).contains(first.share))
}

@Test func theEstimateNeverReadsHiddenCardsOrTheSeed() throws {
    // Swap every card the learner cannot see, including the opponents' hands, the cards
    // still to come and the deck order, and change the seed: the estimate must not move.
    // Multiway after the flop and before it (sampled), and heads-up after the flop (exact).
    let multiway = try decisions(seeds: 0..<60, styles: [.casual, .tag, .station], limit: 2) {
        liveOpponents($0).count >= 2 && $0.visibleBoard.count >= 3
    }
    let preflop = try decisions(seeds: 0..<60, styles: [.casual, .tag, .station], limit: 1) {
        liveOpponents($0).count >= 2 && $0.visibleBoard.isEmpty && $0.amountToCall > 0
    }
    let headsUp = try decisions(seeds: 0..<60, styles: [.casual], limit: 1) { $0.visibleBoard.count >= 3 }
    let spots = multiway + preflop + headsUp
    #expect(spots.count == 4)
    for table in spots {
        let shown = Set(table.learnerHole + table.visibleBoard)
        let hidden = Deck.all.map(\.description).filter { !shown.contains($0) }
        var rng = SplitMix64(seed: 99)
        let swap = Dictionary(uniqueKeysWithValues: zip(hidden, hidden.shuffled(using: &rng)))
        func remap(_ card: Any) -> Any { (card as? String).flatMap { swap[$0] } ?? card }

        var object = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(table)) as? [String: Any])
        object["seed"] = (object["seed"] as? UInt64 ?? 0) &+ 12_345
        object["deck"] = (object["deck"] as? [Any])?.map(remap)
        object["board"] = (object["board"] as? [Any])?.map(remap)
        object["seats"] = (object["seats"] as? [[String: Any]])?.map { seat in
            var seat = seat
            seat["hole"] = (seat["hole"] as? [Any])?.map(remap)
            return seat
        }
        let other = try JSONDecoder().decode(PracticeTableState.self,
                                             from: JSONSerialization.data(withJSONObject: object))
        #expect(other.seats[1].hole != table.seats[1].hole)
        #expect(other.learnerHole == table.learnerHole && other.visibleBoard == table.visibleBoard)
        let original = try #require(PracticeWinChance(table: table))
        #expect(PracticeWinChance(table: other) == original)
    }
}

@Test func anEmptyReadFallsBackToEveryUnseenHand() throws {
    let combos = [[Card("Ah")!, Card("Kd")!], [Card("7c")!, Card("2s")!]]
    let empty = PracticeWinChance.read(seat: 2, style: .tag, combos: combos, weights: [0, 0])
    #expect(!empty.followsActions)
    #expect(empty.range.weights == [1, 1])
    let fitted = PracticeWinChance.read(seat: 2, style: .tag, combos: combos, weights: [0, 0.5])
    #expect(fitted.followsActions)
    #expect(fitted.range.weights == [0, 0.5])
}
