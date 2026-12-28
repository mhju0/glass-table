import GlassTableEngine
import Testing
@testable import GlassTableDrills

/// D84: a finished showdown dealt out again from an earlier street.
struct HandRerunTests {
    private func cards(_ text: String) -> [Card] { Card.parse(text)! }

    private func review(_ holes: [String], board: String, pots: [PracticePot]? = nil) -> PracticeTableReview {
        PracticeTableReview(settlementID: "s", handID: "h", board: cards(board).map(\.description),
                            holeCards: holes.map { cards($0).map(\.description) },
                            contributions: holes.map { _ in 0 }, refunds: holes.map { _ in 0 },
                            payouts: holes.map { _ in 0 },
                            pots: pots ?? [PracticePot(amount: 10, eligibleSeats: Array(holes.indices), winners: [0])],
                            events: [], startingStacks: holes.map { _ in 0 }, endingStacks: holes.map { _ in 0 },
                            learnerEnteredVoluntarily: true, learnerRaisedPreflop: false)
    }

    private func spot(_ holes: [String], board: String, pots: [PracticePot]? = nil) throws -> HandRerunSpot {
        try #require(HandRerunSpot(review(holes, board: board, pots: pots)))
    }

    // MARK: Which hands qualify

    @Test func onlyAShowdownWithTheLearnerQualifies() {
        func pot(_ seats: [Int]) -> PracticePot { PracticePot(amount: 10, eligibleSeats: seats, winners: [seats[0]]) }
        let holes = ["AsQs", "KhKd", "2c2h"]
        let board = "Ks8s4s2d9c"
        #expect(HandRerunSpot(review(holes, board: board, pots: [pot([0])])) == nil, "everyone folded to the learner")
        #expect(HandRerunSpot(review(holes, board: board, pots: [pot([1, 2])])) == nil, "the learner folded")
        #expect(HandRerunSpot(review(holes, board: "Ks8s4s", pots: [pot([0, 1])])) == nil, "the board never came")
        #expect(HandRerunSpot(review(["AsQs", "AsKd"], board: board)) == nil, "a card is on the table twice")
    }

    /// The learner can lose the main pot and win the side pot, so no single result is true.
    @Test func unevenSidePotsAreLeftOut() throws {
        let holes = ["AsQs", "KhKd", "2c2h"]
        let main = PracticePot(amount: 30, eligibleSeats: [0, 1, 2], winners: [1])
        let own = PracticePot(amount: 20, eligibleSeats: [0, 2], winners: [0])
        let others = PracticePot(amount: 20, eligibleSeats: [1, 2], winners: [1])
        #expect(HandRerunSpot(review(holes, board: "Ks8s4h2d9c", pots: [main, own])) == nil)
        // Seat 2 paid into a side pot and folded. It is the learner's whatever the cards say.
        let short = PracticePot(amount: 30, eligibleSeats: [0, 1], winners: [1])
        let alone = PracticePot(amount: 20, eligibleSeats: [0], winners: [0])
        #expect(HandRerunSpot(review(holes, board: "Ks8s4h2d9c", pots: [short, alone])) == nil)
        // A side pot the learner is not in changes nothing for the learner.
        let kept = try spot(holes, board: "Ks8s4h2d9c", pots: [main, others])
        #expect(kept.opponents.map(\.seat) == [1, 2])
    }

    // MARK: What is counted

    @Test func theTurnCountsEveryUnseenRiverOnce() throws {
        // Seats 2 and 3 folded: their cards were never shown, so they stay possible.
        let spot = try spot(["AsQs", "KhKd", "2c2h", "9s8c"], board: "Kc7s4s2d9c",
                            pots: [PracticePot(amount: 10, eligibleSeats: [0, 1], winners: [1])])
        let rerun = try #require(spot.rerun(from: .turn))
        #expect(rerun.total == 44 && rerun.rivers.count == 44)
        #expect(Set(rerun.rivers).isDisjoint(with: Set(cards("AsQsKhKdKc7s4s2d"))))
        #expect(rerun.rivers.contains(cards("9s")[0]))
        #expect(rerun.rivers[rerun.actualIndex] == cards("9c")[0])
        #expect(rerun.actual == .loss)
        // Nine spades are unseen. The 2s fills the kings and the Ks makes four of them.
        let winning = zip(rerun.rivers, rerun.outcomes).filter { $1 == .win }.map(\.0)
        #expect(Set(winning) == Set(cards("3s5s6s8s9sTsJs")))
    }

    @Test(arguments: [PracticeStreet.flop, .turn])
    func headsUpCountsMatchTheHandRecord(street: PracticeStreet) throws {
        let spot = try spot(["AsQs", "KhKd", "2c2h", "9s8c"], board: "Kc7s4s2d9c",
                            pots: [PracticePot(amount: 10, eligibleSeats: [0, 1], winners: [1])])
        let rerun = try #require(spot.rerun(from: street))
        let exact = exactEquityHeadsUp(hero: spot.hero, villain: spot.opponents[0].cards, board: rerun.keptBoard)
        #expect(rerun.coverage == .everyWay)
        #expect(rerun.total == exact.total)
        #expect(rerun.count(.win) == exact.wins)
        #expect(rerun.count(.split) == exact.ties)
        #expect(rerun.count(.loss) == exact.total - exact.wins - exact.ties)
    }

    @Test func preflopDealsAThousandTimesWithThePlayedHandFirst() throws {
        let spot = try spot(["AsAh", "KhKd"], board: "Kc7s4s2d9c")
        let rerun = try #require(spot.rerun(from: .preflop))
        #expect(rerun.coverage == .sample && rerun.total == 1_000)
        #expect(rerun.keptBoard.isEmpty && rerun.rivers.isEmpty)
        #expect(rerun.actualIndex == 0 && rerun.actual == .loss)
        // Aces beat kings about 82% of the time; three standard errors at 1,000 deals is 3.7 points.
        #expect((783...857).contains(rerun.count(.win)))
    }

    @Test func theSameHandAlwaysGivesTheSameDeals() throws {
        let first = try spot(["AsAh", "KhKd"], board: "Kc7s4s2d9c")
        let again = try spot(["AsAh", "KhKd"], board: "Kc7s4s2d9c")
        let other = try spot(["AsAh", "KhKd"], board: "Kc7s4s2d9d")
        for street in HandRerun.streets {
            #expect(first.rerun(from: street) == again.rerun(from: street))
        }
        #expect(first.rerun(from: .preflop)?.outcomes != other.rerun(from: .preflop)?.outcomes)
        #expect(first.rerun(from: .river) == nil)
        #expect(first.rerun(from: .flop, isCancelled: { true }) == nil)
    }

    @Test func oneBetterHandIsEnoughToLoseAndSharingTheBestIsATie() throws {
        // The learner and seat 1 hold the same ace-king. Seat 2 needs a four on the river.
        let spot = try spot(["AsKd", "AhKc", "4c4d"], board: "Ac8s7h2d3s",
                            pots: [PracticePot(amount: 10, eligibleSeats: [0, 1, 2], winners: [0, 1])])
        let rerun = try #require(spot.rerun(from: .turn))
        #expect(rerun.total == 42)
        #expect(rerun.count(.win) == 0)
        let losing = zip(rerun.rivers, rerun.outcomes).filter { $1 == .loss }.map(\.0)
        #expect(Set(losing) == Set(cards("4h4s")))
        #expect(rerun.count(.split) == 40)
        #expect(rerun.actual == .split)
    }

    // MARK: Where it starts

    @Test func theOpeningStreetIsTheLastChoiceWithCardsToCome() throws {
        // Calling down passes through every street, so the last choice with a card to come is the turn.
        var table = PracticeTableState(seed: 5, styles: [.station], handID: "down")
        var step = 0
        while table.review == nil {
            try table.advanceBots()
            guard table.currentSeat == 0, table.review == nil else { continue }
            try table.apply(table.legalActions.contains(.check) ? .check : .call, actionID: "s\(step)")
            step += 1
        }
        let streets = table.events.filter { $0.seat == 0 && $0.action != nil }.map(\.street)
        try #require(streets.contains(.river), "this seed must reach the river")
        #expect(HandRerunSpot.openingStreet(for: table) == .turn)
    }

    // MARK: Words

    private func rerun(_ coverage: HandRerun.Coverage, wins: Int, splits: Int = 0, losses: Int,
                       actual: HandRerun.Outcome, rivers: Bool = false) -> HandRerun {
        let outcomes = Array(repeating: HandRerun.Outcome.win, count: wins)
            + Array(repeating: .split, count: splits) + Array(repeating: .loss, count: losses)
        return HandRerun(street: rivers ? .turn : .flop, coverage: coverage, keptBoard: [], outcomes: outcomes,
                         actualIndex: outcomes.firstIndex(of: actual)!,
                         rivers: rivers ? Array(Deck.all.prefix(outcomes.count)) : [])
    }

    @Test func theUnitFollowsWhatWasCounted() {
        let river = rerun(.everyWay, wins: 9, losses: 35, actual: .loss, rivers: true)
        #expect(river.basis(in: .korean) == "리버로 나올 수 있는 44장")
        #expect(river.basis(in: .english) == "All 44 possible rivers")
        #expect(river.headline(in: .korean) == "44장 중 9장에서 이겨요.")
        #expect(river.placement(in: .korean) == "이번 판은 진 35장 중 하나예요.")
        #expect(river.headline(in: .english) == "You win on 9 of 44 rivers.")
        #expect(river.placement(in: .english) == "This hand was one of the 35 losses.")

        let flop = rerun(.everyWay, wins: 624, splits: 6, losses: 360, actual: .win)
        #expect(flop.basis(in: .korean) == "턴과 리버로 나올 수 있는 990가지")
        #expect(flop.headline(in: .korean) == "990가지 중 624가지에서 이겨요.")
        #expect(flop.headline(in: .english) == "You win 624 times out of 990.")
        #expect(flop.placement(in: .korean) == "이번 판은 이긴 624가지 중 하나예요.")
        #expect(flop.placement(in: .english) == "This hand was one of the 624 wins.")

        let deals = rerun(.sample, wins: 812, splits: 8, losses: 180, actual: .split)
        #expect(deals.basis(in: .korean) == "공용 카드를 1,000번 새로 깐 결과")
        #expect(deals.headline(in: .korean) == "1,000번 중 812번 이겨요.")
        #expect(deals.placement(in: .korean) == "이번 판은 무승부 8번 중 하나예요.")
        #expect(deals.headline(in: .english) == "You win 812 times out of 1,000.")
    }

    @Test func aLoneResultAndACertainOneReadNaturally() {
        let lone = rerun(.everyWay, wins: 43, losses: 1, actual: .loss, rivers: true)
        #expect(lone.placement(in: .korean) == "진 건 이번 판뿐이에요.")
        #expect(lone.placement(in: .english) == "This hand was the only loss.")
        #expect(rerun(.everyWay, wins: 1, losses: 989, actual: .loss).headline(in: .english) == "You win once out of 990.")
        #expect(rerun(.sample, wins: 1, losses: 999, actual: .win).headline(in: .english) == "You win once out of 1,000.")
        #expect(rerun(.sample, wins: 1, losses: 999, actual: .win).headline(in: .korean) == "1,000번 중 1번 이겨요.")

        let certain = rerun(.everyWay, wins: 44, losses: 0, actual: .win, rivers: true)
        #expect(certain.headline(in: .korean) == "어떤 카드가 나와도 이겨요.")
        #expect(certain.placement(in: .korean) == "이번 판도 그중 하나예요.")
        #expect(certain.placement(in: .english) == "This hand is one of them.")

        let never = rerun(.everyWay, wins: 0, splits: 4, losses: 40, actual: .loss, rivers: true)
        #expect(never.headline(in: .korean) == "이기는 카드는 남아 있지 않아요.")
        #expect(never.headline(in: .english) == "No card left lets you win.")
        #expect(rerun(.everyWay, wins: 0, losses: 44, actual: .loss, rivers: true)
            .headline(in: .english) == "You lose whatever comes.")
    }

    // MARK: Where the results lie

    @Test func resultsGatherByOutcomeWithThePlayedHandInsideItsGroup() {
        let mixed = HandRerun(street: .flop, coverage: .everyWay, keptBoard: [],
                              outcomes: [.loss, .win, .split, .loss, .win, .loss, .loss, .loss],
                              actualIndex: 0, rivers: [])
        let slots = mixed.gatheredSlots
        #expect(slots.sorted() == Array(0..<8))
        #expect(slots[1] == 0 && slots[4] == 1)
        #expect(slots[2] == 2)
        // Five losses fill slots 3 to 7, and the played one is the middle one.
        #expect(slots[0] == 5)
    }

    @Test func aFoldedHandIsReportedAsUnseen() throws {
        let folded = try spot(["AsQs", "KhKd", "2c2h"], board: "Kc7s4s2d9c",
                              pots: [PracticePot(amount: 10, eligibleSeats: [0, 1], winners: [1])])
        #expect(folded.hasFoldedHand)
        #expect(try !spot(["AsQs", "KhKd"], board: "Kc7s4s2d9c").hasFoldedHand)
    }

    @Test func countsAreGroupedTheSameWayInEveryRegion() {
        #expect([7, 990, 1_000, 1_007, 12_345].map(HandRerun.grouped) == ["7", "990", "1,000", "1,007", "12,345"])
    }
}
