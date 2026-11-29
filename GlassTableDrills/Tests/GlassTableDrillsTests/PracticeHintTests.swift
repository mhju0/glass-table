// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import Testing
@testable import GlassTableDrills
import GlassTableEngine

@Test func hintPanelShowsExpandsAndCloses() {
    var panel = PracticeHintPanel()
    #expect(panel.face(at: "h#3") == .closed)
    panel.toggleWhy()
    #expect(panel.face(at: "h#3") == .closed, "Why? does nothing while the hint is closed")

    panel.show(at: "h#3")
    #expect(panel.face(at: "h#3") == .verdict)
    panel.toggleWhy()
    #expect(panel.face(at: "h#3") == .why)
    panel.toggleWhy()
    #expect(panel.face(at: "h#3") == .verdict, "Hide folds the math back")

    panel.toggleWhy()
    panel.dismiss()
    #expect(panel.face(at: "h#3") == .closed)
    panel.show(at: "h#3")
    #expect(panel.face(at: "h#3") == .verdict, "Reopening starts without the math")
}

@Test func hintClosesOnceTheLearnerActs() throws {
    for seed in 0..<40 as Range<UInt64> {
        var table = PracticeTableState(seed: seed, styles: [.station, .tag])
        try table.advanceBots()
        guard table.currentSeat == 0, table.street != .finished else { continue }
        var panel = PracticeHintPanel()
        let before = PracticeHintPanel.decision(table)
        panel.show(at: before)
        panel.toggleWhy()
        try table.apply(table.legalActions.contains(.check) ? .check : .call, actionID: "hint-\(seed)")
        // The next decision is a new key, so a stale hint never carries over.
        #expect(PracticeHintPanel.decision(table) != before)
        #expect(panel.face(at: PracticeHintPanel.decision(table)) == .closed)
        return
    }
    Issue.record("No seed reached a learner decision")
}

@Test func hintUsesTheBeginnerChartAndThePublicPrice() throws {
    var sawCall = false, sawFree = false
    for seed in 0..<120 as Range<UInt64> {
        var table = PracticeTableState(seed: seed, styles: [.casual, .lag, .station], startingStack: 40)
        var turn = 0
        try table.advanceBots()
        while table.street != .finished {
            #expect(PracticeHint(table: table) != nil || table.currentSeat != 0)
            if table.currentSeat == 0, let hint = PracticeHint(table: table),
               let facts = PracticeDecisionFacts(table: table) {
                let hole = try #require(Card.parse(table.learnerHole.joined()))
                let board = try #require(Card.parse(table.visibleBoard.joined()))
                let strength = PracticeHandCoach.strength(hole: hole, board: board, topPercent: facts.startingHandTopPercent)
                #expect(hint.strength == strength)
                #expect(hint.verdict == PracticeHandCoach.suggestion(
                    strength: strength, toCall: facts.coachCallCost, needed: facts.coachEquityPercent,
                    boardCount: board.count, legal: table.legalActions))
                #expect(table.legalActions.contains(hint.verdict))
                #expect(hint.toCall == facts.toCall)
                #expect(hint.requiredEquityPercent == facts.requiredEquityPercent)
                #expect(hint.winPercent == nil, "No equity estimate is shown yet")
                if facts.toCall > 0 {
                    sawCall = true
                    let need = try #require(hint.requiredEquityPercent)
                    let frame = table.frame(after: table.replaySteps.count)
                    let price = try #require(PracticeDecisionFacts.callPrice(
                        contributions: frame.committed, call: facts.toCall))
                    #expect(hint.callCost == price.cost)
                    // The need is the call's share of the pot it can win.
                    #expect(abs(Double(need) - Double(facts.toCall) * 100 / Double(hint.potAfterCall)) <= 0.5
                            || hint.potAfterCall < facts.pot + facts.toCall)
                    #expect(hint.potAfterCall <= facts.pot + facts.toCall)
                } else {
                    sawFree = true
                    #expect(hint.potAfterCall == facts.pot)
                    #expect(hint.requiredEquityPercent == nil)
                }
                try table.apply(table.legalActions.contains(.call) ? .call : .check, actionID: "a\(turn)")
            }
            try table.advanceBots()
            turn += 1
        }
        #expect(PracticeHint(table: table) == nil, "A finished hand has no decision")
    }
    #expect(sawCall && sawFree)
}

@Test func oneInIsShownOnlyWhenItRoundsHonestly() {
    for denominator in 2...10 {
        #expect(PracticeHint.oneIn(callCost: 3, pot: 3 * denominator) == denominator)
    }
    #expect(PracticeHint.oneIn(callCost: 3, pot: 10) == nil)
    #expect(PracticeHint.oneIn(callCost: 14, pot: 57) == nil)
    #expect(PracticeHint.oneIn(callCost: 0, pot: 50) == nil)
}

@Test func hintSeparatesSidePotsFromSinglePotEstimates() {
    let table = PracticeTableState(seed: 31, styles: [.station, .station])
    var frame = table.frame(after: 0)
    frame.committed = [0, 10, 4]
    frame.stacks = [20, 20, 0]
    #expect(PracticeHint.hasContestedSidePot(frame, call: 10))
    #expect(!PracticeHint.hasContestedSidePot(frame, call: 4))

    frame.stacks[2] = 6
    #expect(!PracticeHint.hasContestedSidePot(frame, call: 10), "The second opponent can match the call")
    frame.stacks[2] = 0
    frame.folded[2] = true
    #expect(!PracticeHint.hasContestedSidePot(frame, call: 10), "A folded opponent cannot contest either pot")

    let fourSeats = PracticeTableState(seed: 31, styles: [.station, .station, .station])
    var shortBlinds = fourSeats.frame(after: 0)
    shortBlinds.committed = [0, 1, 1, 0]
    shortBlinds.stacks = [10, 0, 0, 10]
    #expect(PracticeHint.hasContestedSidePot(shortBlinds, call: 2), "The funded opponent can match the full call")
}

@Test func shortBigBlindLeavesTheHeadsUpCallFreeAfterRefund() throws {
    let table = PracticeTableState(seed: 97, styles: [.station])
    var frame = table.frame(after: table.replaySteps.count)
    frame.streetCommitted = [1, 1]
    frame.committed = [1, 1]
    frame.stacks = [99, 0]

    let facts = try #require(PracticeDecisionFacts(frame: frame, learnerHole: ["7c", "2d"], visibleBoard: []))
    #expect(facts.toCall == 1)
    #expect(facts.coachCallCost == 0)
    #expect(PracticeHandCoach.suggestion(strength: .weak, toCall: facts.coachCallCost, needed: facts.coachEquityPercent,
                                         boardCount: 0, legal: [.fold, .call]) == .call)
}

@Test func hintAndCoachRejectADrawJustAboveTheTurnPriceCutoff() throws {
    let table = PracticeTableState(seed: 97, styles: [.station])
    var frame = table.frame(after: table.replaySteps.count)
    frame.committed = [31, 52]
    frame.streetCommitted = [0, 21]
    frame.stacks = [69, 48]
    frame.street = .turn
    frame.boardCount = 4

    let facts = try #require(PracticeDecisionFacts(frame: frame, learnerHole: ["5c", "6d"],
                                                   visibleBoard: ["8h", "9s", "Kc", "2d"]))
    #expect(facts.requiredEquityPercent == 20)
    #expect(facts.coachEquityPercent == 21)
    #expect(PracticeHandCoach.suggestion(strength: .draw, toCall: facts.coachCallCost,
                                         needed: facts.coachEquityPercent, boardCount: 4,
                                         legal: [.fold, .call]) == .fold)
    #expect(PracticeHandCoach.verdict(action: .call, strength: .draw, toCall: facts.coachCallCost,
                                      needed: facts.coachEquityPercent, boardCount: 4) == .risky)
}

@Test func riverHintComparesUnroundedShares() {
    let hint = PracticeHint(verdict: .call, strength: .weakPair, boardCount: 5, toCall: 2,
                            potAfterCall: 8, requiredEquityPercent: 25, winShare: 0.2464)
    #expect(hint.winPercent == 25)
    #expect(hint.isEstimateBelowBreakEven == true)
    #expect(hint.with(winShare: 0.25).isEstimateBelowBreakEven == false)
    #expect(hint.with(winShare: 0.2464, sampled: true).isEstimateBelowBreakEven == nil)

    let oddPot = PracticeHint(verdict: .call, strength: .weakPair, boardCount: 5, toCall: 2,
                              potAfterCall: 13, requiredEquityPercent: 15, winShare: 0.155)
    #expect(oddPot.isEstimateBelowBreakEven == nil)

    let earlier = PracticeHint(verdict: .call, strength: .weakPair, boardCount: 4, toCall: 2,
                               potAfterCall: 8, requiredEquityPercent: 25, winShare: 0.2464)
    #expect(earlier.isEstimateBelowBreakEven == nil)
}
