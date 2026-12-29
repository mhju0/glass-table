// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import GlassTableEngine
import XCTest
@testable import GlassTableDrills

final class WholePercentTests: XCTestCase {
    func testTextRoundsAndGuardsTheEnds() {
        XCTAssertEqual(WholePercent.text(67.1), "67")
        XCTAssertEqual(WholePercent.text(26.5), "27")
        XCTAssertEqual(WholePercent.text(0), "0")
        XCTAssertEqual(WholePercent.text(0.3), "<1")
        XCTAssertEqual(WholePercent.text(99.7), ">99")
        XCTAssertEqual(WholePercent.text(100), "100")
    }

    /// The owner's case: three shares of one whole printed as 14 + 27 + 60 = 101.
    func testPartitionNeverExceedsOneHundred() {
        let split = WholePercent.partition([13.8, 26.6, 59.6])
        XCTAssertEqual(split.reduce(0, +), 100)
        XCTAssertEqual(split[0], 14)
        XCTAssertEqual(WholePercent.partition([33.4, 33.3, 33.3]), [34, 33, 33])
        XCTAssertEqual(WholePercent.partition([0.138, 0.266, 0.596]).reduce(0, +), 100)
        XCTAssertEqual(WholePercent.partition([0, 0]), [0, 0])
    }

    func testPartitionKeepsTinySharesVisible() {
        let parts = WholePercent.partition([0.2, 49.9, 49.9])
        XCTAssertEqual(parts.reduce(0, +), 100)
        XCTAssertEqual(parts[0], 1)
    }

    func testPartitionSumsToOneHundredForManyRandomSplits() {
        var rng = SystemRandomNumberGenerator()
        for _ in 0..<2_000 {
            let count = Int.random(in: 2...6, using: &rng)
            let parts = (0..<count).map { _ in Double.random(in: 0...1, using: &rng) }
            let whole = WholePercent.partition(parts)
            XCTAssertEqual(whole.reduce(0, +), 100, "\(parts)")
            XCTAssertTrue(whole.allSatisfy { $0 >= 0 })
        }
    }

    /// The answer and the bar below it name the same share of the same range.
    func testTheFiveSharesAgreeWithPairOrBetter() {
        for index in 0..<150 {
            let hit = HitFrequencySpotGenerator.spot(baseSeed: 0xD74, index: index)
            let read = ActionReadSpotGenerator.spot(baseSeed: 0xD74, index: index)
            for range in [hit.distribution, read.full, read.acted.distribution] {
                let shares = range.wholeShares
                XCTAssertEqual(shares.values.reduce(0, +), 100)
                XCTAssertEqual(String(shares[.weakPair]! + shares[.topPair]! + shares[.strong]!),
                               pctText(range.pairOrBetter * 100), "\(range.shares)")
                for bucket in MadeHand.allCases { XCTAssertEqual(shares[bucket] == 0, range.share(bucket) == 0) }
            }
        }
        XCTAssertEqual(rangeOnBoard(combos: [], board: Card.parse("As7h2c")!).wholeShares.values.reduce(0, +), 0)
    }

    func testDistinctTextsKeepOneDecimalOnlyWhenOptionsWouldCollide() {
        XCTAssertEqual(WholePercent.distinctTexts([7.1, 26.8, 67.1]), ["7", "27", "67"])
        XCTAssertEqual(WholePercent.distinctTexts([33.3, 33.4, 50]), ["33.3", "33.4", "50.0"])
    }

    func testComparedTextsNeverMakeDifferentValuesLookEqualOrReversed() {
        XCTAssertTrue(WholePercent.comparedTexts(25, 51.2) == ("25", "51"))
        XCTAssertTrue(WholePercent.comparedTexts(33.3, 33.4) == ("33.3", "33.4"))
        XCTAssertTrue(WholePercent.comparedTexts(33.3, 33.6) == ("33", "34"))
        XCTAssertTrue(WholePercent.comparedTexts(40, 40) == ("40", "40"))
        XCTAssertTrue(WholePercent.comparedTexts(24.64, 24.5617) == ("24.64", "24.56"))
        XCTAssertTrue(WholePercent.comparedTexts(24.64, 25) == ("24.6", "25.0"))
    }

    func testComplementMakesAPairReadAsOneHundred() {
        for value in stride(from: 0.5, through: 99.0, by: 0.25) {
            let total = Int(WholePercent.text(value))! + Int(WholePercent.complementText(value))!
            XCTAssertEqual(total, 100, "\(value)")
        }
        XCTAssertEqual(WholePercent.complementText(37.5), "62")
        XCTAssertEqual(WholePercent.complementText(0.2), ">99")
    }
}
