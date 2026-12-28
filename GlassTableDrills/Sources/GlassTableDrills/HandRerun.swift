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

    /// Nil unless the learner reached a showdown over one shared set of pots. With uneven
    /// side pots the learner can lose one pot and win another, so no single result is true.
    public init?(_ review: PracticeTableReview) {
        let contested = review.pots.filter { $0.eligibleSeats.count > 1 && $0.eligibleSeats.contains(0) }
        let groups = Set(contested.map { Set($0.eligibleSeats) })
        guard groups.count == 1, let seats = groups.first?.sorted(),
              seats.allSatisfy(review.holeCards.indices.contains),
              let board = Card.parse(review.board.joined()), board.count == 5 else { return nil }
        let hands = seats.compactMap { Card.parse(review.holeCards[$0].joined()) }
        let dealt = board + hands.joined()
        guard hands.count == seats.count, hands.allSatisfy({ $0.count == 2 }),
              Set(dealt).count == dealt.count else { return nil }
        self.hero = hands[0]
        self.opponents = zip(seats, hands).dropFirst().map { Opponent(seat: $0, cards: $1) }
        self.board = board
    }

    /// Where the learner last chose with shared cards still to come. A choice on the river
    /// left nothing to deal, so that hand starts from the turn or earlier.
    public static func openingStreet(for table: PracticeTableState) -> PracticeStreet {
        table.events.last {
            $0.seat == 0 && $0.action != nil && HandRerun.streets.contains($0.street)
        }?.street ?? .preflop
    }

    /// Deals the missing shared cards again. Nil on the river, where none are missing, and
    /// when cancelled. The same spot always gives the same deals in the same order.
    public func rerun(from street: PracticeStreet, isCancelled: () -> Bool = { false }) -> HandRerun? {
        let kept = Array(board.prefix(PracticeTableState.boardCount(street)))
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

    // MARK: Words

    /// How often the learner wins, in counts. The unit follows what was counted: river cards,
    /// ways for two cards to come, or repeated deals.
    public func headline(in language: LearningLanguage) -> String {
        let wins = count(.win), all = Self.grouped(total), won = Self.grouped(wins)
        if let only = Outcome.allCases.first(where: { count($0) == total }) {
            return uniform(only, all: all, in: language)
        }
        if wins == 0 {
            return switch coverage {
            case .everyWay: language.text("이기는 카드는 남아 있지 않아요.", "No card left lets you win.")
            case .sample: language.text("\(all)번 돌려도 한 번도 못 이겨요.", "Dealt \(all) times, you never win.")
            }
        }
        if !rivers.isEmpty {
            return language.text("리버로 나올 수 있는 \(all)장 중 \(won)장에서 이겨요.",
                                 "You win on \(won) of the \(all) possible rivers.")
        }
        return switch coverage {
        case .everyWay: language.text("턴과 리버가 나오는 \(all)가지 중 \(won)가지에서 이겨요.",
                                      "You win \(won) of the \(all) ways the turn and river can come.")
        case .sample: language.text("\(all)번 돌리면 \(won)번 이겨요.", "Dealt \(all) times, you win \(won).")
        }
    }

    /// Every deal ends the same way.
    private func uniform(_ outcome: Outcome, all: String, in language: LearningLanguage) -> String {
        switch (coverage, outcome) {
        case (.everyWay, .win): language.text("어떤 카드가 나와도 이겨요.", "You win whatever comes.")
        case (.everyWay, .split): language.text("어떤 카드가 나와도 무승부예요.", "You tie whatever comes.")
        case (.everyWay, .loss): language.text("어떤 카드가 나와도 져요.", "You lose whatever comes.")
        case (.sample, .win): language.text("\(all)번 돌리면 모두 이겨요.", "Dealt \(all) times, you win them all.")
        case (.sample, .split): language.text("\(all)번 돌리면 모두 무승부예요.", "Dealt \(all) times, you always tie.")
        case (.sample, .loss): language.text("\(all)번 돌리면 모두 져요.", "Dealt \(all) times, you lose them all.")
        }
    }

    /// Where the played hand sits among the deals. Nil when every deal ends the same way, since
    /// the headline already covers it.
    public func placement(in language: LearningLanguage) -> String? {
        let same = count(actual)
        guard same < total else { return nil }
        let unit = !rivers.isEmpty ? "장" : coverage == .everyWay ? "가지" : "번"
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
