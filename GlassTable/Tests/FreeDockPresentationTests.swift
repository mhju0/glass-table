import Testing
import GlassTableDrills
@testable import GlassTable

struct FreeDockPresentationTests {
    @Test func replayChoicesIgnoreUnshownActions() throws {
        var table = PracticeTableState(seed: 97, styles: [.tag, .station, .lag])
        try table.advanceBots()
        let shown = table.replaySteps.count
        let before = FreeDockChoices(frame: table.frame(after: shown))
        try table.apply(.call, actionID: "call")
        try table.advanceBots()
        let after = FreeDockChoices(frame: table.frame(after: shown))
        #expect(after == before)
    }

    @Test func preflopPriceRetainsPublicBigBlindFloor() {
        let table = PracticeTableState(seed: 97, styles: [.tag])
        let choices = FreeDockChoices(frame: table.frame(after: 0))
        #expect(choices.owed == 2)
        #expect(choices.price == 2)
        #expect(!choices.bet)
        #expect(!choices.allIn)
    }

    /// Folding the small blind loses one chip, so English needs its singular.
    @Test func resultStatesTheLearnersChipsInBothLanguages() {
        #expect([12, -1, 0].map { FreeTableWords.net($0, language: .english) } == ["+12 chips", "−1 chip", "±0 chips"])
        #expect([12, -1, 0].map { FreeTableWords.net($0, language: .korean) } == ["+12칩", "−1칩", "±0칩"])
    }

    /// A plus sign at the table means chips won, so nothing paid in carries one.
    @Test func actionsReadLikeTheTable() throws {
        var table = PracticeTableState(seed: 1, styles: [.station, .station, .station])
        let actions: [PracticeAction] = [.raise(to: 20), .call, .call, .fold, .check, .raise(to: 30)]
        for (index, action) in actions.enumerated() { try table.apply(action, actionID: "words-\(index)") }
        #expect(table.events.map { FreeTableWords.event($0, language: .korean) }
            == ["스몰 블라인드 1칩", "빅 블라인드 2칩", "20칩까지 레이즈", "콜 20칩", "콜 19칩", "폴드", "체크", "벳 30칩"])
        #expect(table.events.map { FreeTableWords.event($0, language: .english) }
            == ["Small blind 1", "Big blind 2", "Raised to 20", "Called 20", "Called 19", "Folded", "Checked", "Bet 30"])
    }

    /// The breakdown makes the panel taller. A bet that came back after folds is not worth it.
    @Test(arguments: [("fold", false), ("refund", true), ("sidepots", true), ("odd", true)])
    func breakdownWaitsForSomethingToExplain(kind: String, offered: Bool) throws {
        let review = try #require(try FreeTableReplayFixtures.table(kind).review)
        if kind == "fold" { #expect(review.refunds.contains { $0 > 0 }) }
        #expect(FreePotBreakdown.explains(review) == offered)
    }
}
