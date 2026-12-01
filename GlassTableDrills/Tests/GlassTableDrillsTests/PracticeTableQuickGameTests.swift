// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import Foundation
import Testing
@testable import GlassTableDrills

/// Plays the current hand to settlement with the learner always calling or checking.
private func finishHand(_ table: inout PracticeTableState, tag: String) throws {
    var turn = 0
    try table.advanceBots()
    while table.street != .finished {
        try table.apply(table.legalActions.contains(.call) ? .call : .check, actionID: "\(tag)-\(turn)")
        try table.advanceBots()
        turn += 1
    }
}

@Test func quickGameStartsShortAndEndsAfterItsHandLimit() throws {
    var table = PracticeTableState(seed: 3, styles: [.nit, .station, .lag], startingStack: 40, handLimit: 3)
    #expect(table.startingStack == 40)
    #expect(table.seats.map { $0.stack + $0.committed } == [40, 40, 40, 40])
    for hand in 0..<3 {
        #expect(!table.isGameOver)
        try finishHand(&table, tag: "h\(hand)")
        try table.validate()
        let decoded = try JSONDecoder().decode(PracticeTableState.self, from: JSONEncoder().encode(table))
        try decoded.validate()
        #expect(decoded == table)
        if hand < 2 { try table.nextHand(handID: "hand-\(hand + 1)") }
    }
    #expect(table.isGameOver)
    #expect(throws: PracticeTableError.gameOver) { try table.nextHand(handID: "one-too-many") }
    let remainingChips: Int = table.seats.map(\.stack).reduce(0, +)
    let refilledChips: Int = table.refills.reduce(0, +)
    #expect(remainingChips == 160 + refilledChips)
}

@Test func quickGameRefillsABustedComputerToTheQuickStackAndEndsWhenTheLearnerBusts() throws {
    var botBust: PracticeTableState?
    var learnerBust: PracticeTableState?
    for seed in 0..<400 where botBust == nil || learnerBust == nil {
        var table = PracticeTableState(seed: UInt64(seed), styles: [.maniac], startingStack: 6, handLimit: 50)
        for hand in 0..<50 {
            try finishHand(&table, tag: "s\(seed)-h\(hand)")
            if table.seats[0].stack == 0 { learnerBust = learnerBust ?? table; break }
            if table.seats[1].stack == 0 { botBust = botBust ?? table; break }
            try table.nextHand(handID: "s\(seed)-hand-\(hand + 1)")
        }
    }
    var refilled = try #require(botBust)
    #expect(!refilled.isGameOver)
    try refilled.nextHand(handID: "after-bust")
    #expect(refilled.refills == [0, 6])
    try refilled.validate()

    let over = try #require(learnerBust)
    #expect(over.isGameOver)
    #expect(over.handNumber + 1 < 50)
}

@Test func longTableKeepsHundredChipsNoEndingAndItsSavedShape() throws {
    var table = PracticeTableState(seed: 9, styles: [.nit, .station, .lag])
    #expect(table.startingStack == 100)
    #expect(table.handLimit == nil)
    try finishHand(&table, tag: "long")
    #expect(!table.isGameOver)
    // A table saved before quick games existed has neither key and must still load.
    let json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(table)) as? [String: Any])
    #expect(json["quickStack"] == nil)
    #expect(json["handLimit"] == nil)
    let decoded = try JSONDecoder().decode(PracticeTableState.self, from: JSONEncoder().encode(table))
    try decoded.validate()
    #expect(decoded == table)
}

@Test func knockoutSkipsBustedSeatAndUsesHeadsUpBlinds() throws {
    var candidate: PracticeTableState?
    for seed in 0..<200 where candidate == nil {
        var table = PracticeTableState(seed: UInt64(seed), styles: [.station, .maniac],
                                       handID: "first-hand", startingStack: 6, handLimit: 10, knockouts: true)
        for hand in 0..<9 {
            try finishHand(&table, tag: "knockout-\(hand)")
            let funded = table.seats.map(\.stack).filter { $0 > 0 }.count
            if funded == 2, table.seats[0].stack > 0, hand == 0 { candidate = table; break }
            if table.isGameOver { break }
            try table.nextHand(handID: "knockout-hand-\(hand + 1)")
        }
    }
    let first = try #require(candidate)
    #expect(first.remainingPlayers(settled: false) == 3)
    #expect(first.remainingPlayers(settled: true) == 2)
    let out = try #require(first.seats.firstIndex { $0.stack == 0 })
    let clockwise = (1...first.seatCount).map { (first.dealer + $0) % first.seatCount }
    let dealer = try #require(clockwise.first { $0 != out })
    var next = first
    try next.nextHand(handID: "heads-up")
    #expect(next.remainingPlayers(settled: false) == 2)
    #expect(next.dealer == dealer)
    #expect(next.events.prefix(2).map(\.seat) == [dealer, clockwise.first { $0 != out && $0 != dealer }])
    #expect(next.events.first?.label == "small blind")
    #expect(next.frame(after: 0).folded[out])
    #expect(next.refills == [0, 0, 0])
    try finishHand(&next, tag: "heads-up")
    #expect(next.review?.holeCards[out].isEmpty == true)
    #expect(next.review?.pots.allSatisfy { !$0.eligibleSeats.contains(out) } == true)
    #expect(next.seats.map(\.stack).reduce(0, +) == 18)
    try next.validate()

    var saved = ProgressState(tableState: next)
    saved.captureQuickPlay(first)
    saved.saveQuickPlaySnapshot(next)
    try saved.validateQuickPlayArchive()


}

@Test func terminalKnockoutIsArchivedOnceWithoutOpeningAnotherSession() throws {
    var candidate: PracticeTableState?
    for seed in 0..<50 where candidate == nil {
        var table = PracticeTableState(seed: UInt64(seed), styles: [.maniac], handID: "terminal",
                                       startingStack: 2, handLimit: 10, knockouts: true)
        try finishHand(&table, tag: "terminal")
        if table.seats[0].stack > 0, table.seats[1].stack == 0 { candidate = table }
    }
    var table = try #require(candidate)
    #expect(table.isGameOver)
    #expect(throws: PracticeTableError.gameOver) { try table.nextHand(handID: "after-win") }
    var saved = ProgressState(tableState: table)
    let fallback = try #require(saved.finishedQuickPlaySession)
    #expect(fallback.hands == [table])
    #expect(fallback.endReason == .completed)
    #expect(saved.quickPlaySessions.isEmpty)
    try fallback.validate()
    saved.saveQuickPlaySnapshot(table)
    #expect(saved.finishedQuickPlaySession == saved.quickPlaySessions.first)
    let initial = saved
    saved.finishQuickPlay(table)
    #expect(saved == initial)
    #expect(saved.activeQuickPlaySessionID == nil)
    #expect(saved.quickPlaySessions.first?.endReason == .completed)
    try saved.validateQuickPlayArchive()
}

@Test func headsUpTransitionAdvancesTheBigBlindWhenTheButtonBusts() throws {
    var transition: PracticeTableState?
    for seed in 0..<140 where transition == nil {
        var table = PracticeTableState(seed: UInt64(seed), styles: [.station, .maniac],
                                       startingStack: 10, handLimit: 10, knockouts: true)
        for hand in 0..<9 {
            try finishHand(&table, tag: "rotation-\(hand)")
            if !table.isGameOver, table.dealer != 0, table.seats[table.dealer].stack == 0,
               table.review?.startingStacks.allSatisfy({ $0 > 0 }) == true,
               table.seats.filter({ $0.stack > 0 }).count == 2 {
                transition = table
                break
            }
            if table.isGameOver { break }
            try table.nextHand(handID: "rotation-next-\(hand)")
        }
    }
    var table = try #require(transition)
    let previousBigBlind = table.events[1].seat
    let nextBigBlind = try #require((1...table.seatCount).map { (previousBigBlind + $0) % table.seatCount }
        .first(where: { table.seats[$0].stack > 0 }))
    try table.nextHand(handID: "heads-up-after-button-bust")
    #expect(table.events[1].seat == nextBigBlind)
    #expect(table.dealer != nextBigBlind)
    try table.validate()
}

@Test func bigBlindAdvancesWhenFourSeatsDropToThree() throws {
    var candidate: PracticeTableState?
    for seed in 0..<200 where candidate == nil {
        var table = PracticeTableState(seed: UInt64(seed), styles: [.station, .maniac, .station],
                                       startingStack: 8, handLimit: 10, knockouts: true)
        try finishHand(&table, tag: "four-to-three")
        if !table.isGameOver, table.seats.filter({ $0.stack > 0 }).count == 3,
           table.seats[table.events[0].seat].stack == 0 {
            candidate = table
        }
    }
    var table = try #require(candidate)
    let oldBigBlind = table.events[1].seat
    let nextBigBlind = try #require((1...table.seatCount).map { (oldBigBlind + $0) % table.seatCount }
        .first(where: { table.seats[$0].stack > 0 }))
    try table.nextHand(handID: "three-remain")
    #expect(table.events[1].seat == nextBigBlind)
    try table.validate()
}

@Test func foldedBlindChipsBelongToTheSameDisplayedPot() throws {
    let table = PracticeTableState.settlementFixture(contributions: [6, 6, 1, 0],
        folded: [false, false, true, true], holes: [["As", "Kd"], ["Qs", "Jd"], ["3h", "4d"], ["5c", "6s"]],
        board: ["Ah", "7c", "8s", "2h", "Th"], dealer: 0)
    let review = try #require(table.review)
    #expect(review.pots.count == 2)
    #expect(review.displayedPots.map(\.amount) == [13])
    #expect(review.displayedPots.first?.winners == [0])
}

@Test func knockoutPlacementUsesStacksForSimultaneousElimination() {
    let final = PracticeTableReview(settlementID: "final", handID: "final", board: [],
        holeCards: [], contributions: [], refunds: [], payouts: [], pots: [], events: [],
        startingStacks: [10, 18, 0, 12], endingStacks: [0, 0, 0, 40],
        learnerEnteredVoluntarily: true, learnerRaisedPreflop: false)
    #expect(final.learnerKnockoutPlace == 3)
    #expect(!final.learnerSharesKnockoutPlace)
}

@Test func matchedShortBlindsRunOutWithoutAVoluntaryCall() throws {
    var table = PracticeTableState(seed: 164, styles: [.casual, .casual, .casual],
                                   startingStack: 40, handLimit: 10, knockouts: true)
    for hand in 0..<9 {
        var turn = 0
        try table.advanceBots()
        while table.street != .finished {
            let action = try #require(table.legalActions.last)
            try table.apply(action, actionID: "short-blind-\(hand)-\(turn)")
            try table.advanceBots()
            turn += 1
        }
        try table.nextHand(handID: "hand-\(hand + 1)")
    }

    let review = try #require(table.review)
    #expect(table.street == .finished)
    #expect(table.events.map(\.chips) == [1, 1])
    #expect(table.events.map(\.seat) == [0, 2])
    #expect(review.board.count == 5)
    #expect(review.pots.first?.eligibleSeats == [0, 2])
    #expect(review.refunds == [0, 0, 0, 0])
    #expect(!review.learnerEnteredVoluntarily)
    try table.validate()
}

@Test func boardPlayRequiresEveryWinnerToUseTheSharedFive() throws {
    let board = ["8h", "5s", "As", "5c", "8c"]
    let folded = [false, false, true, true]
    for (first, second, playsBoard) in [
        (["3d", "6s"], ["Qc", "Jh"], true),
        (["8d", "6s"], ["8s", "Jh"], false)
    ] {
        let table = PracticeTableState.settlementFixture(contributions: [6, 6, 1, 0], folded: folded,
            holes: [first, second, ["Ks", "Td"], ["2s", "4c"]], board: board, dealer: 0)
        let review = try #require(table.review)
        let pot = try #require(review.displayedPots.first)
        #expect(pot.winners == [0, 1])
        #expect(pot.amount == 13)
        #expect(review.splitUsesBoard(pot) == playsBoard)
        #expect(review.payouts == [6, 7, 0, 0])
    }
}

@Test func finishedReviewCombinesTheActiveArchiveWithItsTerminalSnapshot() throws {
    var table = PracticeTableState(seed: 31, styles: [.station], handID: "archived-first",
                                   startingStack: 40, handLimit: 2)
    try finishHand(&table, tag: "first")
    let first = table
    var state = ProgressState(tableState: table)
    state.captureQuickPlay(first)

    try table.nextHand(handID: "archived-second")
    try finishHand(&table, tag: "second")
    state.tableState = table
    try state.validateQuickPlayArchive()

    let session = try #require(state.finishedQuickPlaySession)
    #expect(session.hands == [first, table])
    #expect(session.endReason == .completed)
    #expect(session.id == state.activeQuickPlaySessionID)
    try session.validate()
}

@Test func reachingTheHandCapRanksTiedBustedSeatsByTheirFinalStacks() throws {
    var table = PracticeTableState(seed: 37, styles: [.casual, .station, .lag],
                                   startingStack: 5, handLimit: 4, knockouts: true)
    let choices: [[PracticeAction]] = [[.fold], [.call, .fold], [], []]
    for (hand, actions) in choices.enumerated() {
        if hand > 0 { try table.nextHand(handID: "hand-\(hand)") }
        try table.advanceBots()
        for action in actions {
            try table.apply(action, actionID: "act-\(table.events.count)")
            try table.advanceBots()
        }
        try #require(table.street == .finished)
    }
    #expect(table.review?.startingStacks == [1, 4, 5, 10])
    #expect(table.seats.map(\.stack) == [0, 2, 0, 18])
    #expect(table.isGameOver)
    #expect(table.learnerSharesPlace)
    #expect(table.learnerPlace == 3)
}
