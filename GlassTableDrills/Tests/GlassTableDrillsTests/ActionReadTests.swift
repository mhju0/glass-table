// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import XCTest
import GlassTableEngine
@testable import GlassTableDrills

/// Spec: docs/specs/2026-08-04-r4-s3-postflop-policy-design.md §4, §7.6.
final class ActionReadTests: XCTestCase {

    func testTheSameCheckNeedsItsOpponentAssumptionToHaveOneAnswer() throws {
        let board = try XCTUnwrap(Card.parse("As7h2c"))
        let nit = ActionReadSpot(villainSeat: .co, villain: .nit, board: board, action: .check)
        let tag = ActionReadSpot(villainSeat: .co, villain: .tag, board: board, action: .check)
        XCTAssertEqual(nit.actionLine(in: .korean), tag.actionLine(in: .korean))
        XCTAssertGreaterThan(abs(nit.pairOrBetterPct - tag.pairOrBetterPct), 20)
        for language in [LearningLanguage.korean, .english] {
            XCTAssertNotEqual(nit.gradingAssumption(in: language), tag.gradingAssumption(in: language))
            XCTAssertNotEqual(nit.policyAssumption(in: language), tag.policyAssumption(in: language))
            for spot in [nit, tag] {
                XCTAssertTrue(spot.gradingAssumption(in: language).contains(spot.villain.beginnerTitle(in: language)))
                XCTAssertTrue(spot.policyAssumption(in: language).contains(
                    spot.actedBucketList(in: language, inSentence: language == .english)))
                XCTAssertFalse(spot.policyAssumption(in: language).contains("%"), "state the policy, not the answer")
                let reveal = gradeActionRead(estimate: Estimate(point: spot.pairOrBetterPct, lo: 0, hi: 100),
                                             spot: spot, language: language)
                XCTAssertEqual(reveal.band, .spotOn)
            }
        }
    }

    func testGenerationIsDeterministic() {
        for i in 0..<10 {
            XCTAssertEqual(ActionReadSpotGenerator.spot(baseSeed: 11, index: i),
                           ActionReadSpotGenerator.spot(baseSeed: 11, index: i))
        }
    }

    func testSpotsAreAlwaysGradeable() {
        for i in 0..<60 {
            let s = ActionReadSpotGenerator.spot(baseSeed: 0xACE, index: i)
            XCTAssertEqual(s.board.count, 3)
            XCTAssertGreaterThan(s.acted.combos, 0, "an empty action set is not a spot")
            // Spec §4.1: the certain tells are walkthrough material, not questions.
            XCTAssertLessThanOrEqual(s.pairOrBetterPct, 99.5, "spot \(i)")
            XCTAssertGreaterThanOrEqual(s.pairOrBetterPct, 0.5, "spot \(i)")
        }
    }

    func testBothActionsActuallyOccur() {
        var seen = Set<PostflopAction>()
        for i in 0..<40 {
            seen.insert(ActionReadSpotGenerator.spot(baseSeed: 0xBEEF, index: i).action)
        }
        XCTAssertEqual(seen, Set(PostflopAction.allCases))
    }

    func testGradeBandsMatchHitFrequencys() {
        let s = ActionReadSpotGenerator.spot(baseSeed: 1, index: 0)
        let correct = s.pairOrBetterPct
        func band(_ off: Double) -> GradeBand {
            gradeActionRead(estimate: Estimate(point: correct + off,
                                               lo: correct - 20, hi: correct + 20),
                            spot: s).band
        }
        XCTAssertEqual(band(0), .spotOn)
        XCTAssertEqual(band(5), .spotOn)
        XCTAssertEqual(band(12), .close)
        XCTAssertEqual(band(13), .off)
    }

    /// The reveal must print the rule the number came from, and both percentages —
    /// the acted range's and the full range's — or the "checkable" claim is empty.
    func testTheRevealShowsItsWork() {
        for i in 0..<20 {
            let s = ActionReadSpotGenerator.spot(baseSeed: 0xFACE, index: i)
            let r = gradeActionRead(estimate: Estimate(point: 50, lo: 40, hi: 60), spot: s)
            XCTAssertTrue(r.whyText.contains(s.leftBucketList(in: .korean, after: s.acted)), r.whyText)
            XCTAssertTrue(r.whyText.contains(pctText(s.pairOrBetterPct)), r.whyText)
            XCTAssertTrue(r.whyText.contains(pctText(s.full.pairOrBetter * 100)), r.whyText)
        }
    }

    /// "Stronger" and "weaker" need both measures: pairs, and top pair or better. A bet without the
    /// weak pairs leaves fewer pairs and more strong hands, so it is neither.
    func testTheDirectionSentenceIsTrue() {
        var seen: [String: Int] = [:]
        for i in 0..<300 {
            let s = ActionReadSpotGenerator.spot(baseSeed: 0xD1, index: i)
            let why = gradeActionRead(estimate: Estimate(point: 50, lo: 40, hi: 60), spot: s).whyText
            func strong(_ d: RangeOnBoard) -> Double { (d.share(.topPair) + d.share(.strong)) * 100 }
            let acted = s.acted.distribution
            let pairs = s.pairOrBetterPct - s.full.pairOrBetter * 100, top = strong(acted) - strong(s.full)
            if why.contains("강한 쪽으로") {
                XCTAssertTrue(pairs > 0 && top > 0, why); seen["stronger", default: 0] += 1
            } else if why.contains("약한 쪽으로") {
                XCTAssertTrue(pairs < 0 && top < 0, why); seen["weaker", default: 0] += 1
            } else if why.contains("거의 바꾸지") {
                XCTAssertTrue(abs(pairs) <= 1 && abs(top) <= 1, why); seen["unchanged", default: 0] += 1
            } else {
                XCTAssertTrue(why.contains("탑 페어 이상은"), why); seen["both numbers", default: 0] += 1
                XCTAssertFalse(pairs > 1 && top > 1, why)
                XCTAssertFalse(pairs < -1 && top < -1, why)
            }
        }
        XCTAssertGreaterThan(seen["stronger", default: 0], 20, "\(seen)")
        XCTAssertGreaterThan(seen["both numbers", default: 0], 20, "\(seen)")
    }

    // Wiring.

    func testActionReadIsAnEstimationConceptTaughtOnce() {
        XCTAssertTrue(Concept.actionRead.isEstimation)
        let taught = Curriculum.allNodes.filter {
            Curriculum.taughtConcept(of: $0) == .actionRead
        }
        XCTAssertEqual(taught.map(\.id), ["u7-actionRead"])
    }

    func testTheWalkthroughShowsRuleThenBars() {
        let s = ActionReadSpotGenerator.spot(baseSeed: 1, index: 0)
        let beats = BeatScript.actionRead(s)
        XCTAssertEqual(beats.count, 5)
        // The rule beat renders the policy as an action list, one line per bucket.
        guard case let .actionList(lines, _) = beats[2].focus else {
            return XCTFail("beat 3 must show the policy table")
        }
        XCTAssertEqual(lines.count, MadeHand.allCases.count)
        // Both bar beats carry before AND after — the shape change is the lesson.
        for i in [3, 4] {
            guard case let .buckets(bars) = beats[i].focus else {
                return XCTFail("beat \(i + 1) must show the bars")
            }
            XCTAssertEqual(bars.count, 2)
        }
        XCTAssertTrue(beats.allSatisfy { $0.focus != .none })
    }
}
