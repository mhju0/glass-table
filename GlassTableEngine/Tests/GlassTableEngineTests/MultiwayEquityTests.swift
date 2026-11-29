// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import XCTest
@testable import GlassTableEngine

final class MultiwayEquityTests: XCTestCase {
    private func combos(_ notation: [String]) -> [[Card]] { notation.map { Card.parse($0)! } }

    func testOneOpponentMatchesExactHeadsUpWithinSamplingError() {
        let hero = Card.parse("AhKh")!, board = Card.parse("Kd7c2s")!
        let villain = combos(["QsQd", "7h7d", "AcQc", "JcTc", "9s8s", "Ks9d"])
        let sampled = monteCarloEquityMultiway(
            hero: hero, opponents: [WeightedRange(combos: villain, weights: Array(repeating: 1, count: villain.count))],
            board: board, samples: 20_000, seed: 7)!
        XCTAssertEqual(sampled, equityVsRange(hero: hero, villainCombos: villain, board: board), accuracy: 0.01)
    }

    func testWeightsShiftTheDraw() {
        // All the weight on one hand is that hand heads-up.
        let hero = Card.parse("AhKh")!, board = Card.parse("Kd7c2s")!
        let villain = combos(["QsQd", "7h7d"])
        let sampled = monteCarloEquityMultiway(
            hero: hero, opponents: [WeightedRange(combos: villain, weights: [0, 3])],
            board: board, samples: 20_000, seed: 7)!
        let exact = exactEquityHeadsUp(hero: hero, villain: villain[1], board: board).equity
        XCTAssertEqual(sampled, exact, accuracy: 0.01)
    }

    func testThreeWayKnownHandsMatchesEnumeration() {
        let hero = Card.parse("AsAd")!, board = Card.parse("9h8h2c")!
        let a = combos(["KsKd"]), b = combos(["ThJh"])
        let sampled = monteCarloEquityMultiway(
            hero: hero, opponents: [WeightedRange(combos: a, weights: [1]), WeightedRange(combos: b, weights: [1])],
            board: board, samples: 30_000, seed: 3)!
        // Every turn and river, ties split evenly.
        var share = 0.0, total = 0
        let dead = Set(hero + board + a[0] + b[0])
        let rest = Deck.all.filter { !dead.contains($0) }
        for i in rest.indices { for j in rest.indices where j > i {
            let full = board + [rest[i], rest[j]]
            let keys = [hero, a[0], b[0]].map { evaluate7($0 + full) }
            let best = keys.max()!
            if keys[0] == best { share += 1 / Double(keys.filter { $0 == best }.count) }
            total += 1
        } }
        XCTAssertEqual(sampled, share / Double(total), accuracy: 0.01)
    }

    func testSameSeedSameAnswerAndEmptyRangeIsNil() {
        let hero = Card.parse("7c7d")!
        let r = WeightedRange(combos: combos(["AsKs", "QhJh", "2s2h"]), weights: [1, 0.5, 0.25])
        let first = monteCarloEquityMultiway(hero: hero, opponents: [r, r], board: [], samples: 4_000, seed: 11)
        XCTAssertEqual(first, monteCarloEquityMultiway(hero: hero, opponents: [r, r], board: [], samples: 4_000, seed: 11))
        XCTAssertNotNil(first)
        let blocked = WeightedRange(combos: combos(["7cAs"]), weights: [1])
        XCTAssertNil(monteCarloEquityMultiway(hero: hero, opponents: [blocked], board: [], samples: 100, seed: 1))
        XCTAssertNil(monteCarloEquityMultiway(hero: hero, opponents: [WeightedRange(combos: combos(["AsKs"]), weights: [0])],
                                              board: [], samples: 100, seed: 1))
    }

    func testDealNeedsEnoughCardsToCompleteTheBoard() {
        let hero = Array(Deck.all.prefix(2))
        let opponents = (0..<23).map { index in
            let start = 2 + 2 * index
            return WeightedRange(combos: [Array(Deck.all[start..<(start + 2)])], weights: [1])
        }
        XCTAssertNil(monteCarloEquityMultiway(hero: hero, opponents: opponents, board: [], samples: 1, seed: 11))
        XCTAssertNotNil(monteCarloEquityMultiway(hero: hero, opponents: Array(opponents.dropLast()), board: [],
                                                 samples: 1, seed: 11))
    }

    func testReturnsNoEstimateWhenTheAttemptCapPreventsAFullSample() throws {
        let hero = try XCTUnwrap(Card.parse("AdAh"))
        let board = try XCTUnwrap(Card.parse("2c3d4s7h9c"))
        let sameHand = try XCTUnwrap(Card.parse("AsKs"))
        let rareHand = try XCTUnwrap(Card.parse("QsJs"))
        let fixed = WeightedRange(combos: [sameHand], weights: [1])
        let overlapping = WeightedRange(combos: [sameHand, rareHand], weights: [39, 1])
        XCTAssertTrue((1...20).contains { seed in
            monteCarloEquityMultiway(hero: hero, opponents: [fixed, overlapping], board: board,
                                     samples: 1, seed: UInt64(seed)) != nil
        }, "Some legal deals exist")
        XCTAssertNil(monteCarloEquityMultiway(hero: hero, opponents: [fixed, overlapping], board: board,
                                             samples: 100, seed: 1))
    }

    func testEqualLargeFiniteWeightsMatchUnitWeights() throws {
        let hero = try XCTUnwrap(Card.parse("AdAh"))
        let board = try XCTUnwrap(Card.parse("2c3d4s7h9c"))
        let hands = combos(["AsKs", "7s7c"])
        let unit = WeightedRange(combos: hands, weights: [1, 1])
        let large = WeightedRange(combos: hands, weights: [.greatestFiniteMagnitude, .greatestFiniteMagnitude])
        let expected = monteCarloEquityMultiway(hero: hero, opponents: [unit], board: board,
                                               samples: 1_000, seed: 7)
        XCTAssertNotNil(expected)
        XCTAssertEqual(monteCarloEquityMultiway(hero: hero, opponents: [large], board: board,
                                               samples: 1_000, seed: 7), expected)
    }

    func testCancellationDiscardsPartialEquity() throws {
        let hero = try XCTUnwrap(Card.parse("AdAh"))
        let flop = try XCTUnwrap(Card.parse("2c3d4s"))
        let opponents = combos(["AsKs", "QsJs", "9s8s"])
        var checks = 0
        let exact = exactEquitiesHeadsUp(hero: hero, villainCombos: opponents, board: flop) {
            checks += 1
            return checks == 3
        }
        XCTAssertNil(exact)
        XCTAssertEqual(checks, 3)

        checks = 0
        let range = WeightedRange(combos: opponents, weights: [1, 1, 1])
        let sampled = monteCarloEquityMultiway(hero: hero, opponents: [range], board: flop,
                                               samples: 200, seed: 1) {
            checks += 1
            return checks == 2
        }
        XCTAssertNil(sampled)
        XCTAssertEqual(checks, 2)
    }
}
