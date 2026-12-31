// Copyright (c) 2026 Michael Ju (github.com/mhju0)
@testable import GlassTable
import GlassTableDrills
import GlassTableEngine
import XCTest

/// The hint and the hand review put sentences together from the hand at the table. The dock
/// grows with the hint, so a longer note in one language would move the whole table.
final class FreeTableLineParityTests: XCTestCase {
    private typealias Slot = LineParity.Slot
    /// The hint on the dock and on its own "Why?" page.
    private let dock: CGFloat = 293, page: CGFloat = 315

    func testEveryHintNoteWrapsAlikeInBothLanguages() throws {
        var parity = try LineParity()
        for (pending, sampled, follows) in product([false, true], [false, true], [false, true]) {
            for (board, pot, share) in product([0, 3, 4, 5], [39, 40], [0.1, 0.9]) {
                for estimate in [share, nil] {
                    let hint = PracticeHint(verdict: .call, strength: .draw, boardCount: board, toCall: 10,
                                            potAfterCall: pot, requiredEquityPercent: 25, winShare: estimate,
                                            winFollowsActions: follows, winIsSampled: sampled,
                                            hasPendingOpponentCall: pending)
                    for (expanded, width) in [(false, dock), (true, dock), (true, page)] {
                        parity.add("note", Slot(name: "hint note \(width)", face: .regular, size: 13, width: width)) {
                            FreeHintCard.comparisonNotes(hint, expanded: expanded, in: $0)
                        }
                    }
                }
            }
        }
        XCTAssertGreaterThan(parity.blocks.count, 200)
        try parity.check("hint-notes")
    }

    func testChartAndPriceSentencesWrapAlikeInBothLanguages() throws {
        var parity = try LineParity()
        let coach = Slot(name: "coach", face: .regular, size: 14, width: Slot.card)
        let rule = Slot(name: "hint rule", face: .regular, size: 14, width: dock)
        for strength in PracticeCoachStep.Strength.allCases {
            for choice in [PracticeAction.fold, .check, .call, .raise(to: 8)] {
                for refunded in [false, true] {
                    for slot in [coach, rule] {
                        parity.add("\(strength) \(choice)", slot) {
                            FreeTableWords.chartAdvice(strength, recommendation: choice, isRefundedCall: refunded, language: $0)
                        }
                    }
                }
            }
        }
        for verdict in [PracticeCoachStep.Verdict.good, .fine, .risky] {
            parity.add("\(verdict)", Slot(name: "verdict", face: .semibold, size: 15, width: 282)) {
                FreeTableWords.verdict(verdict, language: $0)
            }
        }
        for top in [1, 15, 45, 100] {
            parity.add("rank \(top)", coach) { PracticeDecisionFacts.startingHandRank(top, language: $0) }
        }
        for facts in try decisions() {
            parity.add("price", coach) { FreeTableWords.breakEven(facts, language: $0) }
        }
        try parity.check("coach")
    }

    /// Who paid what and won with what, in the result dock and on the review sheet. A straight
    /// flush is left out: its Korean name is long enough for a second line, and it hardly comes.
    func testPotBreakdownWrapsAlikeInBothLanguages() throws {
        var parity = try LineParity()
        for (seat, chips, category) in product([0, 1, 2, 3], [(2, 5), (12, 48), (40, 100), (100, 400)], Array(0...7)) {
            for rank in 2...14 {
                for width in [LineParity.Slot.page - 20, LineParity.Slot.page] {
                    parity.add("pot", Slot(name: "pot breakdown \(width)", face: .regular, size: 14, width: width)) {
                        FreePotBreakdown.winnerLine(seat, paid: chips.0, won: chips.1,
                                                    hand: HandBrief(category: category, topRank: rank), in: $0)
                    }
                }
            }
        }
        try parity.check("pot-breakdown")
    }

    /// The prices of real hands, played by calling.
    private func decisions() throws -> [PracticeDecisionFacts] {
        var found: [PracticeDecisionFacts] = []
        for seed in UInt64(1)...40 {
            var table = PracticeTableState(seed: seed, styles: [.lag, .station, .maniac])
            while table.street != .finished {
                try table.advanceBots()
                guard let facts = PracticeDecisionFacts(table: table) else { break }
                if facts.requiredEquityPercent != nil { found.append(facts) }
                try table.apply(facts.toCall == 0 ? .check : .call, actionID: UUID().uuidString)
            }
        }
        XCTAssertTrue(found.contains(where: \.hasPendingOpponentCall))
        return found
    }

    private func product<A, B, C>(_ a: [A], _ b: [B], _ c: [C]) -> [(A, B, C)] {
        a.flatMap { first in b.flatMap { second in c.map { (first, second, $0) } } }
    }
}
