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

    /// A fold never wins a hand, so the line says who folded.
    @Test func aFoldWinSaysWhoFolded() {
        func line(_ winner: Int, _ seated: [Int]) -> [String] {
            [LearningLanguage.korean, .english].map { FreeTableWords.foldWin(winner, seated: seated, language: $0) }
        }
        #expect(line(0, [0, 1, 2, 3]) == ["모두 폴드해서 이겼어요", "You won: everyone folded"])
        #expect(line(2, [0, 1, 2, 3]) == ["모두 폴드해서 마이클이 이겼어요", "Mike wins: everyone folded"])
        #expect(line(0, [0, 3]) == ["상대가 폴드해서 이겼어요", "You won: Alex folded"])
        #expect(line(1, [0, 1]) == ["내가 폴드해서 토마스가 이겼어요", "Tom wins: you folded"])
    }

    private static let severalWinners: [(pots: [[Int]], korean: String, english: String)] = [
        ([[0, 1]], "팟을 나눴어요", "Split pot"),
        ([[0, 1], [0]], "팟을 나눴어요", "Split pot"),
        ([[1, 2]], "토마스와 마이클이 팟을 나눴어요", "Tom and Mike split the pot"),
        ([[1, 2, 3]], "토마스, 마이클, 알렉스가 팟을 나눴어요", "Tom, Mike and Alex split the pot"),
        ([[3], [2]], "마이클과 알렉스가 이겼어요", "Mike and Alex win"),
        ([[0], [1, 2]], "메인 팟을 가져갔어요", "Won the main pot"),
        ([[0, 1], [1]], "메인 팟을 나눴어요", "Split the main pot"),
        ([[3], [0]], "사이드 팟을 가져갔어요", "Won a side pot"),
        ([[3], [0, 1]], "사이드 팟을 나눴어요", "Split a side pot"),
    ]

    /// A line without a name is about the learner, so it claims only the part they took.
    @Test func severalWinnersClaimOnlyTheirPart() {
        for hand in Self.severalWinners {
            #expect(FreeTableWords.sharedPots(hand.pots, boardPlays: false, language: .korean) == hand.korean)
            #expect(FreeTableWords.sharedPots(hand.pots, boardPlays: false, language: .english) == hand.english)
        }
    }

    /// The shared cards explain only a split the learner is part of.
    @Test func aBoardSplitNamesTheSharedCardsToTheLearner() {
        #expect(FreeTableWords.sharedPots([[0, 1, 2]], boardPlays: true, language: .korean) == "공용 카드로 팟을 나눴어요")
        #expect(FreeTableWords.sharedPots([[0, 1, 2]], boardPlays: true, language: .english) == "Split pot on the shared cards")
        #expect(FreeTableWords.sharedPots([[1, 2]], boardPlays: true, language: .english) == "Tom and Mike split the pot")
    }

    /// The breakdown makes the panel taller. A bet that came back after folds is not worth it.
    @Test(arguments: [("fold", false), ("refund", true), ("sidepots", true), ("odd", true)])
    func breakdownWaitsForSomethingToExplain(kind: String, offered: Bool) throws {
        let review = try #require(try FreeTableReplayFixtures.table(kind).review)
        if kind == "fold" { #expect(review.refunds.contains { $0 > 0 }) }
        #expect(FreePotBreakdown.explains(review) == offered)
    }
}
