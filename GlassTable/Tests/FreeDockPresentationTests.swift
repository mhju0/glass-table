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

    /// The breakdown makes the panel taller. A bet that came back after folds is not worth it.
    @Test(arguments: [("fold", false), ("refund", true), ("sidepots", true), ("odd", true)])
    func breakdownWaitsForSomethingToExplain(kind: String, offered: Bool) throws {
        let review = try #require(try FreeTableReplayFixtures.table(kind).review)
        if kind == "fold" { #expect(review.refunds.contains { $0 > 0 }) }
        #expect(FreePotBreakdown.explains(review) == offered)
    }
}
