// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import GlassTableEngine

/// A finished showdown that can be dealt out again from an earlier street (D84).
///
/// The revealed hands stay where they are and only the shared cards still to come are dealt
/// again. A folded hand was never shown, so its cards count as unseen. The hand record's
/// revealed-cards equity uses the same rule, so one spot never shows two answers.
public struct HandRerunSpot: Equatable, Sendable {
    public struct Opponent: Equatable, Sendable {
        public let seat: Int
        public let cards: [Card]
    }

    public let hero: [Card]
    public let opponents: [Opponent]
    /// The five shared cards that were really dealt.
    public let board: [Card]
    /// Someone folded, so two of the unseen cards were really gone. The screen says so.
    public let hasFoldedHand: Bool

    /// Nil unless the learner reached a showdown over one shared set of pots. With uneven
    /// side pots the learner can lose one pot and win another, so no single result is true.
    /// That includes a side pot left to the learner alone after the others folded.
    public init?(_ review: PracticeTableReview) {
        let groups = Set(review.pots.map { Set($0.eligibleSeats) }.filter { $0.contains(0) })
        guard groups.count == 1, let seats = groups.first?.sorted(), seats.count > 1,
              seats.allSatisfy(review.holeCards.indices.contains),
              let board = Card.parse(review.board.joined()), board.count == 5 else { return nil }
        let hands = seats.compactMap { Card.parse(review.holeCards[$0].joined()) }
        let dealt = board + hands.joined()
        guard hands.count == seats.count, hands.allSatisfy({ $0.count == 2 }),
              Set(dealt).count == dealt.count else { return nil }
        self.hero = hands[0]
        self.opponents = zip(seats, hands).dropFirst().map { Opponent(seat: $0, cards: $1) }
        self.board = board
        self.hasFoldedHand = review.holeCards.indices.contains {
            !seats.contains($0) && !review.holeCards[$0].isEmpty
        }
    }

    /// Where the learner last chose with shared cards still to come. A choice on the river
    /// left nothing to deal, so that hand starts from the turn or earlier.
    public static func openingStreet(for table: PracticeTableState) -> PracticeStreet {
        table.events.last {
            $0.seat == 0 && $0.action != nil && HandRerun.streets.contains($0.street)
        }?.street ?? .preflop
    }

    /// The shared cards that stay face up when the hand runs again from this street.
    public func keptBoard(from street: PracticeStreet) -> [Card] {
        Array(board.prefix(PracticeTableState.boardCount(street)))
    }

    /// Deals the missing shared cards again. Nil on the river, where none are missing, and
    /// when cancelled. The same spot always gives the same deals in the same order.
    public func rerun(from street: PracticeStreet, isCancelled: () -> Bool = { false }) -> HandRerun? {
        let kept = keptBoard(from: street)
        let missing = Array(board.dropFirst(kept.count))
        guard !missing.isEmpty, !isCancelled() else { return nil }
        let seen = Set(hero + opponents.flatMap(\.cards) + kept)
        let unseen = Deck.all.filter { !seen.contains($0) }

        let coverage: HandRerun.Coverage
        let deals: [[Card]]
        let actualIndex: Int
        switch missing.count {
        case 1:
            coverage = .everyWay
            deals = unseen.map { [$0] }
            actualIndex = unseen.firstIndex(of: missing[0])!
        case 2:
            coverage = .everyWay
            deals = [missing] + shuffledPairs(of: unseen, except: Set(missing), street: street)
            actualIndex = 0
        default:
            coverage = .sample
            deals = [missing] + samples(of: unseen, choose: missing.count,
                                        times: HandRerun.sampleSize - 1, street: street)
            actualIndex = 0
        }

        var outcomes: [HandRerun.Outcome] = []
        outcomes.reserveCapacity(deals.count)
        for deal in deals {
            guard !isCancelled() else { return nil }
            outcomes.append(outcome(on: kept + deal))
        }
        return HandRerun(street: street, coverage: coverage, keptBoard: kept, outcomes: outcomes,
                         actualIndex: actualIndex, rivers: missing.count == 1 ? unseen : [])
    }

    /// The learner's result against every revealed hand at once. One better hand is enough to lose.
    private func outcome(on board: [Card]) -> HandRerun.Outcome {
        var result = HandRerun.Outcome.win
        for opponent in opponents {
            switch compareHands(hero: hero + board, villain: opponent.cards + board) {
            case 1: return .loss
            case 2: result = .split
            default: break
            }
        }
        return result
    }

    private func shuffledPairs(of unseen: [Card], except dealt: Set<Card>, street: PracticeStreet) -> [[Card]] {
        var pairs: [[Card]] = []
        for i in unseen.indices {
            for j in unseen.indices where j > i && Set([unseen[i], unseen[j]]) != dealt {
                pairs.append([unseen[i], unseen[j]])
            }
        }
        var rng = SplitMix64(seed: seed(street))
        for i in pairs.indices.dropLast() {
            pairs.swapAt(i, i + Int(rng.next() % UInt64(pairs.count - i)))
        }
        return pairs
    }

    private func samples(of unseen: [Card], choose count: Int, times: Int, street: PracticeStreet) -> [[Card]] {
        var rng = SplitMix64(seed: seed(street))
        var deck = unseen
        return (0..<times).map { _ in
            for i in 0..<count {
                deck.swapAt(i, i + Int(rng.next() % UInt64(deck.count - i)))
            }
            return Array(deck.prefix(count))
        }
    }

    /// Stable across launches, unlike `hashValue`.
    private func seed(_ street: PracticeStreet) -> UInt64 {
        let cards = (hero + opponents.flatMap(\.cards) + board).map(\.description).joined()
        return DailyHand.fnv1a64(cards + street.rawValue)
    }
}

/// Every result of one hand dealt out again. The hand that was really played is one of them.
public struct HandRerun: Equatable, Sendable {
    public enum Outcome: Int, CaseIterable, Sendable { case win, split, loss }

    public enum Coverage: Equatable, Sendable {
        /// Each way the missing cards can come, exactly once.
        case everyWay
        /// This hand and 999 more deals: five missing cards can come more than a million ways.
        case sample
    }

    /// Streets with shared cards still to come.
    public static let streets: [PracticeStreet] = [.preflop, .flop, .turn]
    public static let sampleSize = 1_000

    public let street: PracticeStreet
    public let coverage: Coverage
    /// The shared cards that stay on the table.
    public let keptBoard: [Card]
    /// One result per deal, in dealt order.
    public let outcomes: [Outcome]
    /// Where the hand that was really played sits in `outcomes`.
    public let actualIndex: Int
    /// The river of each deal, in the order of `outcomes`, when the river is the only card missing.
    public let rivers: [Card]

    public var total: Int { outcomes.count }
    public var actual: Outcome { outcomes[actualIndex] }

    public func count(_ outcome: Outcome) -> Int {
        outcomes.reduce(0) { $0 + ($1 == outcome ? 1 : 0) }
    }

    /// Where each deal lies once the results gather: wins, then ties, then losses. The played
    /// hand takes the middle of its group. Its place inside the group means nothing, and at
    /// the edge it would look like a near miss.
    public var gatheredSlots: [Int] {
        var slots = Array(repeating: 0, count: total)
        var start = 0
        for outcome in Outcome.allCases {
            var group = outcomes.indices.filter { outcomes[$0] == outcome && $0 != actualIndex }
            if outcome == actual { group.insert(actualIndex, at: group.count / 2) }
            for (offset, deal) in group.enumerated() { slots[deal] = start + offset }
            start += group.count
        }
        return slots
    }

    // MARK: Words

    /// What was counted: river cards, ways for two cards to come, or repeated deals. It
    /// labels the results, so the headline can stay one short line on every street.
    public func basis(in language: LearningLanguage) -> String {
        let all = Self.grouped(total)
        if !rivers.isEmpty {
            return language.text("리버로 나올 수 있는 \(all)장", "All \(all) possible rivers")
        }
        return switch coverage {
        case .everyWay: language.text("턴과 리버로 나올 수 있는 \(all)가지", "All \(all) turn and river pairs")
        case .sample: language.text("공용 카드를 \(all)번 새로 깐 결과", "Shared cards dealt \(all) times")
        }
    }

    private var koreanUnit: String { !rivers.isEmpty ? "장" : coverage == .everyWay ? "가지" : "번" }

    /// How often the learner wins, in counts.
    public func headline(in language: LearningLanguage) -> String {
        let wins = count(.win), all = Self.grouped(total), won = Self.grouped(wins)
        if let only = Outcome.allCases.first(where: { count($0) == total }) {
            return uniform(only, all: all, in: language)
        }
        if wins == 0 {
            return switch coverage {
            case .everyWay: language.text("이기는 카드는 남아 있지 않아요.", "No card left lets you win.")
            case .sample: language.text("\(all)번 중 한 번도 못 이겨요.", "You never win in \(all) deals.")
            }
        }
        if !rivers.isEmpty {
            return language.text("\(all)장 중 \(won)장에서 이겨요.", "You win on \(won) of \(all) rivers.")
        }
        let english = wins == 1 ? "You win once out of \(all)." : "You win \(won) times out of \(all)."
        return switch coverage {
        case .everyWay: language.text("\(all)가지 중 \(won)가지에서 이겨요.", english)
        case .sample: language.text("\(all)번 중 \(won)번 이겨요.", english)
        }
    }

    /// Every deal ends the same way.
    private func uniform(_ outcome: Outcome, all: String, in language: LearningLanguage) -> String {
        switch (coverage, outcome) {
        case (.everyWay, .win): language.text("어떤 카드가 나와도 이겨요.", "You win whatever comes.")
        case (.everyWay, .split): language.text("어떤 카드가 나와도 무승부예요.", "You tie whatever comes.")
        case (.everyWay, .loss): language.text("어떤 카드가 나와도 져요.", "You lose whatever comes.")
        case (.sample, .win): language.text("\(all)번 모두 이겨요.", "You win all \(all) deals.")
        case (.sample, .split): language.text("\(all)번 모두 무승부예요.", "You tie all \(all) deals.")
        case (.sample, .loss): language.text("\(all)번 모두 져요.", "You lose all \(all) deals.")
        }
    }

    /// Where the played hand sits among the deals.
    public func placement(in language: LearningLanguage) -> String {
        let same = count(actual)
        guard same < total else { return language.text("이번 판도 그중 하나예요.", "This hand is one of them.") }
        let unit = koreanUnit
        if same == 1 {
            return switch actual {
            case .win: language.text("이긴 건 이번 판뿐이에요.", "This hand was the only win.")
            case .split: language.text("무승부는 이번 판뿐이에요.", "This hand was the only tie.")
            case .loss: language.text("진 건 이번 판뿐이에요.", "This hand was the only loss.")
            }
        }
        let shown = Self.grouped(same)
        return switch actual {
        case .win: language.text("이번 판은 이긴 \(shown)\(unit) 중 하나예요.", "This hand was one of the \(shown) wins.")
        case .split: language.text("이번 판은 무승부 \(shown)\(unit) 중 하나예요.", "This hand was one of the \(shown) ties.")
        case .loss: language.text("이번 판은 진 \(shown)\(unit) 중 하나예요.", "This hand was one of the \(shown) losses.")
        }
    }

    /// "1,000" in both languages, whatever the phone's region.
    public static func grouped(_ number: Int) -> String {
        number < 1_000 ? String(number)
            : "\(number / 1_000)," + String(String(number % 1_000 + 1_000).dropFirst())
    }
}
