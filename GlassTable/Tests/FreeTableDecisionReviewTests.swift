// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import Testing
import UIKit
import GlassTableDrills
import GlassTableEngine
@testable import GlassTable

struct FreeTableDecisionReviewTests {
    @Test func liveHandHasNoReviewChanceRows() throws {
        var table = PracticeTableState(seed: 97, styles: [.station])
        try table.advanceBots()
        #expect(FreeTableDecisionSnapshot.rows(table: table).isEmpty)
    }

    @Test func FoldedOpponentDoesNotQualifyForEquity() throws {
        var table = PracticeTableState(seed: 97, styles: [.station])
        try table.advanceBots()
        try table.apply(.fold, actionID: "hero-fold")
        let rows = FreeTableDecisionSnapshot.rows(table: table)
        #expect(rows.count == 1)
        #expect(rows[0].villain == nil)
        #expect(!rows[0].isMultiway)
        #expect(rows[0].board.isEmpty)
    }

    @Test func automaticHeadsUpShowdownUsesDecisionStreetOnly() throws {
        var candidates: [PracticeTableState] = []
        for seed in 97..<147 {
            var candidate = PracticeTableState(seed: UInt64(seed), styles: [.station])
            try candidate.advanceBots()
            guard candidate.legalActions.contains(where: { if case .raise = $0 { true } else { false } }) else { continue }
            try candidate.apply(.raise(to: 100), actionID: "hero-allin")
            try candidate.advanceBots()
            if candidate.review?.board.count == 5 { candidates.append(candidate); break }
        }
        let table = try #require(candidates.first)
        let rows = FreeTableDecisionSnapshot.rows(table: table)
        #expect(table.review != nil)
        #expect(rows.count == 1)
        #expect(rows[0].villain?.count == 2)
        #expect(rows[0].board.isEmpty)
    }

    @Test func equityCacheReturnsExactTieFraction() async throws {
        let cache = FreeTableEquityCache()
        let row = FreeTableDecisionSnapshot(id: "river", street: .river, callCost: 1, potAfterCall: 4, hasPendingOpponentCall: false,
            hero: try #require(Card.parse("AsKd")), villain: try #require(Card.parse("AcKh")), isMultiway: false,
            board: try #require(Card.parse("2s3d4c5h6s")))
        let first = await cache.equity(for: row)
        #expect(first == 0.5)
        #expect(await cache.equity(for: row) == first)
    }
    @Test func multiwayAndRepeatedStreetDecisionsUseDistinctPublicSnapshots() throws {
        var table = PracticeTableState(seed: 31, styles: [.station, .station])
        try table.apply(.raise(to: 4), actionID: "hero-open")
        try table.apply(.fold, actionID: "sb-fold")
        try table.apply(.raise(to: 6), actionID: "bb-reraise")
        try table.apply(.call, actionID: "hero-call")
        for index in 0..<3 {
            try table.apply(.raise(to: 2), actionID: "bb-bet-\(index)")
            try table.apply(.call, actionID: "hero-call-\(index)")
        }
        let rows = FreeTableDecisionSnapshot.rows(table: table)
        #expect(rows.count == 5)
        #expect(rows[0].villain == nil)
        #expect(rows[0].hasPendingOpponentCall)
        #expect(rows[0].isMultiway)
        #expect(rows[1].villain != nil)
        #expect(!rows[1].isMultiway)
        #expect(rows[0].street == rows[1].street)
        #expect(Set(rows.map(\.id)).count == rows.count)
    }

    @Test func equityCacheRemainsBoundedAcrossDistinctRequests() async throws {
        let cache = FreeTableEquityCache()
        let hero = try #require(Card.parse("AsKd"))
        let villain = try #require(Card.parse("AcKh"))
        let prefix = try #require(Card.parse("2s3d4c5h"))
        let available = Deck.all.filter { !(hero + villain + prefix).contains($0) }
        for card in available.prefix(13) {
            let row = FreeTableDecisionSnapshot(id: card.description, street: .river, callCost: 1, potAfterCall: 4, hasPendingOpponentCall: false,
                                               hero: hero, villain: villain, isMultiway: false, board: prefix + [card])
            #expect(await cache.equity(for: row) != nil)
        }
        #expect(await cache.cachedEntryCount == 12)
    }

    @Test func allInOpponentStillCountsAsLiveAtCallDecision() throws {
        var table = PracticeTableState(seed: 31, styles: [.station])
        try table.apply(.call, actionID: "hero-limp")
        try table.apply(.raise(to: 100), actionID: "computer-allin")
        #expect(table.seats[1].stack == 0)
        try table.apply(.call, actionID: "hero-allin-call")
        let rows = FreeTableDecisionSnapshot.rows(table: table)
        #expect(rows.count == 2)
        #expect(rows.last?.breakEvenShare == 0.49)
        #expect(rows.allSatisfy { $0.villain != nil })
    }

    @Test func historyKeepsTheSameFractionalPriceAsTheLiveHint() throws {
        var table = PracticeTableState(seed: 31, styles: [.station])
        try table.apply(.raise(to: 49), actionID: "hero-open")
        try table.apply(.call, actionID: "opponent-call")
        try table.apply(.raise(to: 50), actionID: "opponent-bet")
        let hint = try #require(PracticeHint(table: table))
        try table.apply(.call, actionID: "hero-call")
        for index in 0..<4 {
            try table.apply(.check, actionID: "check-\(index)")
        }

        let row = try #require(FreeTableDecisionSnapshot.rows(table: table).last)
        #expect(row.callCost == 50)
        #expect(row.potAfterCall == 198)
        #expect(row.breakEvenShare == hint.breakEvenShare)
        #expect(!row.hasPendingOpponentCall)
        #expect(FreeTableWords.potShare(callCost: row.callCost, pot: row.potAfterCall,
                                       in: .english) == "about 25% of the pot")
    }

    @Test func hintShowsAnExactFractionOrAnApproximatePercentage() {
        #expect(FreeTableWords.potShare(callCost: 2, pot: 8, in: .english) == "1/4 of the pot")
        #expect(FreeTableWords.potShare(callCost: 5, pot: 30, in: .english) == "1/6 of the pot")
        #expect(FreeTableWords.potShare(callCost: 3, pot: 10, in: .english) == "30% of the pot")
        #expect(FreeTableWords.potShare(callCost: 2, pot: 8, in: .korean) == "팟의 1/4")
        #expect(FreeTableWords.potShare(callCost: 14, pot: 57, in: .english) == "about 25% of the pot")
        let bet = PracticeHint(verdict: .raise(to: 6), strength: .topPair, boardCount: 3, toCall: 0,
                               potAfterCall: 12, requiredEquityPercent: nil)
        let raise = PracticeHint(verdict: .raise(to: 6), strength: .premium, boardCount: 0, toCall: 2,
                                 potAfterCall: 5, requiredEquityPercent: 40)
        #expect(FreeHintCard.verdictName(bet, in: .english) == "Bet")
        #expect(FreeHintCard.verdictName(raise, in: .english) == "Raise")
        #expect(FreeTableView.role(of: .call) == .passive)
        #expect(FreeTableView.role(of: .raise(to: 6)) == .aggressive)
    }

    @Test func hintExplainsTheAvailableActionWhenARaiseIsBlocked() {
        let call = PracticeHint(verdict: .call, strength: .premium, boardCount: 0, toCall: 4,
                                potAfterCall: 8, requiredEquityPercent: 50)
        let raise = PracticeHint(verdict: .raise(to: 8), strength: .premium, boardCount: 0, toCall: 4,
                                 potAfterCall: 8, requiredEquityPercent: 50)
        #expect(FreeHintCard.rule(call, in: .english) == "You can't raise here. Call to stay in the hand.")
        #expect(FreeHintCard.rule(raise, in: .english).hasPrefix("Raise strong starting hands"))
    }

    @Test func gameRecapUsesSavedActionCountsAndExactDenominator() {
        let english = QuickPlayRecapWords.headline(folds: 1, checks: 2, calls: 5, bets: 1, raises: 1,
                                                   language: .english)
        #expect(english.contains("You chose to call most often in this game's saved hands"))
        #expect(english.contains("5 of 10 decisions"))
        let korean = QuickPlayRecapWords.headline(folds: 1, checks: 2, calls: 5, bets: 1, raises: 1,
                                                  language: .korean)
        #expect(korean.contains("콜을 가장 많이"))
        #expect(korean.contains("전체 선택 10번 중 5번"))
    }

    @Test func gameRecapHandlesTiedActionsAndNoDecisions() {
        let tied = QuickPlayRecapWords.headline(folds: 0, checks: 3, calls: 3, bets: 0, raises: 1,
                                                language: .english)
        #expect(tied.contains("Tied for most in this game's saved hands: check, call"))
        #expect(tied.contains("3 of 7 decisions each"))
        let zero = QuickPlayRecapWords.headline(folds: 0, checks: 0, calls: 0, bets: 0, raises: 0,
                                                language: .english)
        #expect(zero == "No player decisions in this game's saved hands · 0 decisions")
        #expect(!zero.contains("most often"))
    }

    @Test func opponentWagerCopyStatesStreetAndHeldCategoryWithoutIntentLabels() {
        let air = FreeTableCoachWords.revealLine(street: .flop, held: .air, raised: false,
                                                language: .english)
        #expect(air == "Flop bet: no pair and no draw")
        let pair = FreeTableCoachWords.revealLine(street: .turn, held: .weakPair, raised: true,
                                                 language: .english)
        #expect(pair == "Turn raise: weak pair")
        let korean = FreeTableCoachWords.revealLine(street: .flop, held: .air, raised: false,
                                                   language: .korean)
        #expect(korean == "플랍 벳 당시 패: 페어·드로우 없음")
        for text in [air, pair, korean] {
            #expect(!text.contains("bluff"))
            #expect(!text.contains("real"))
            #expect(!text.contains("블러프"))
            #expect(!text.contains("진짜"))
        }
    }

    @Test func hintShowsMorePrecisionWhenTwoSharesAreCompared() {
        let hint = PracticeHint(verdict: .call, strength: .weakPair, boardCount: 5, toCall: 2,
                                potAfterCall: 8, requiredEquityPercent: 25, winShare: 0.2464)
        #expect(FreeHintCard.estimatedShare(hint) == "24.6%")
        #expect(FreeTableWords.potShare(callCost: 1457, pot: 5932, comparedTo: 0.2464, in: .english) == "about 24.56% of the pot")
        #expect(FreeHintCard.estimatedShare(hint.with(winShare: 0.2464, sampled: true)) == "25%")
    }

    /// The share a call needs stands beside the learner's own share, so both are percentages.
    @Test func theNeededShareUsesTheSameUnitAsTheLearnersShare() {
        #expect(FreeTableWords.neededPercent(callCost: 2, pot: 8) == "25%")
        #expect(FreeTableWords.neededPercent(callCost: 14, pot: 57) == "25%")
        #expect(FreeTableWords.neededPercent(callCost: 1457, pot: 5932, comparedTo: 0.2464) == "24.56%")
        #expect(FreeTableWords.neededPercent(callCost: 2, pot: 8, comparedTo: 0.33) == "25%")
    }

    @Test func hintCallsOutWhenTheCallCommitsTheWholeStack() {
        let hint = PracticeHint(verdict: .call, strength: .topPair, boardCount: 5, toCall: 4,
                                potAfterCall: 10, requiredEquityPercent: 40, isAllInCall: true)
        #expect(FreeHintCard.verdictName(hint, in: .english) == "All-in call")
        #expect(FreeHintCard.verdictName(hint, in: .korean) == "올인 콜")
    }
}
