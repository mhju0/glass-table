// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import GlassTableEngine

/// The hands one opponent could hold, given how they played this hand so far.
public struct PracticeOpponentRead: Equatable, Sendable {
    public let seat: Int
    public let style: Archetype
    public let range: WeightedRange
    /// False when no hand fits the actions and the read fell back to every unseen hand.
    public let followsActions: Bool
}

/// The learner's chance to win the hand from here, against what each live opponent
/// could hold after the way they bet. Built from public facts only: the learner's own
/// cards, the shared cards and the action list, replayed through the bots' own policy.
public struct PracticeWinChance: Equatable, Sendable {
    public enum Method: Equatable, Sendable {
        /// Every board completion against every weighted hand: heads-up after the flop.
        case exact
        /// Fixed-seed sampling: preflop, or more than one opponent.
        case sampled(samples: Int)
    }

    /// The learner's share of the pot on average, 0 to 1: the chance of beating every
    /// live opponent at showdown, ties split, as if it were one pot. Side pots a short
    /// all-in opens are not split out, so beside the side-pot-aware "need" percent this
    /// can understate a learner who beats only the bigger stacks.
    public let share: Double
    public let method: Method
    public let reads: [PracticeOpponentRead]

    public var percent: Int { Int((share * 100).rounded()) }
    /// False when some read fell back to every unseen hand.
    public var followsActions: Bool { reads.allSatisfy(\.followsActions) }

    /// Samples for the sampled cases. At this count the standard error is under 0.4
    /// percentage points; see `PracticeWinChanceTests` for the measured cost.
    public static let samples = 16_000
    /// A fixed seed, not the table's: the same public spot always gets the same number.
    static let sampleSeed: UInt64 = 0x4849_4E54

    public init?(table: PracticeTableState, isCancelled: () -> Bool = { false }) {
        guard !isCancelled(), table.street != .finished, table.currentSeat == 0,
              let hero = Card.parse(table.learnerHole.joined()), hero.count == 2,
              let board = Card.parse(table.visibleBoard.joined()) else { return nil }
        let reads = Self.reads(table, isCancelled: isCancelled)
        // A cancelled read stops early and is incomplete, so it gives no number.
        guard !reads.isEmpty, !isCancelled() else { return nil }
        if reads.count == 1, board.count >= 3 {
            // Hands their actions ruled out weigh nothing, so they are not enumerated.
            let kept = zip(reads[0].range.combos, reads[0].range.weights).filter { $0.1 > 0 }
            guard let equities = exactEquitiesHeadsUp(hero: hero, villainCombos: kept.map(\.0),
                                                     board: board, isCancelled: isCancelled) else { return nil }
            share = zip(equities, kept).reduce(0) { $0 + $1.0 * $1.1.1 } / kept.reduce(0) { $0 + $1.1 }
            method = .exact
        } else {
            guard let sampled = monteCarloEquityMultiway(hero: hero, opponents: reads.map(\.range), board: board,
                                                         samples: Self.samples, seed: Self.sampleSeed,
                                                         isCancelled: isCancelled)
            else { return nil }
            share = sampled
            method = .sampled(samples: Self.samples)
        }
        guard !isCancelled() else { return nil }
        self.reads = reads
    }

    /// One read per opponent still in the hand. Each unseen hand starts at weight 1 and,
    /// at every action that opponent took, is multiplied by the chance the policy takes
    /// that same action holding it: 1 or 0 for the fixed styles, and for the casual style
    /// the share of its seeded rolls that lead there. The roll itself is never read.
    static func reads(_ table: PracticeTableState, isCancelled: () -> Bool = { false }) -> [PracticeOpponentRead] {
        let visible = table.visibleBoard
        let seen = Set(table.learnerHole + visible)
        let unseen = Deck.all.filter { !seen.contains($0.description) }
        var combos: [[Card]] = []
        for i in unseen.indices { for j in unseen.indices where j > i { combos.append([unseen[i], unseen[j]]) } }
        let holes = combos.map { $0.map(\.description) }
        let folded = table.frame(after: table.replaySteps.count).folded
        let live = table.computerSeats.filter { !folded[$0.seat] }
        var weights = Dictionary(uniqueKeysWithValues: live.map { ($0.seat, [Double](repeating: 1, count: combos.count)) })
        let replayed = table.publicReplay { before, event in
            guard !isCancelled(), var row = weights[event.seat], let action = event.action else { return }
            let board = Array(visible.prefix(PracticeTableState.boardCount(event.street)))
            for index in row.indices where row[index] > 0 {
                row[index] *= likelihood(of: action, before.botView(seat: event.seat, hole: holes[index],
                                                                    board: board, roll: 0))
            }
            weights[event.seat] = row
        }
        // A replay that lost track of the hand read only part of it: use every hand instead.
        return live.map { read(seat: $0.seat, style: $0.style, combos: combos,
                               weights: replayed ? weights[$0.seat] ?? [] : []) }
    }

    /// The real hand always fits, since the replay rebuilds each bot's own view. An empty
    /// read means the replay and the bots disagree, for example after a policy change;
    /// every unseen hand is then more honest than no number at all.
    static func read(seat: Int, style: Archetype, combos: [[Card]], weights: [Double]) -> PracticeOpponentRead {
        let fits = weights.count == combos.count && weights.contains { $0 > 0 }
        return PracticeOpponentRead(seat: seat, style: style,
                                    range: WeightedRange(combos: combos,
                                                         weights: fits ? weights : Array(repeating: 1, count: combos.count)),
                                    followsActions: fits)
    }

    /// The chance the policy chose `action` from `view`, over the rolls it could have had.
    static func likelihood(of action: PracticeAction, _ view: PracticeBotView) -> Double {
        guard view.style == .casual else { return PracticeBotPolicy.action(for: view) == action ? 1 : 0 }
        // The casual policy only compares its chance with the cuts, so one roll at the
        // start of each band speaks for the whole band.
        let edges = [0] + PracticeBotPolicy.casualChanceCuts + [1]
        var chance = 0.0
        var probe = view
        for (start, end) in zip(edges, edges.dropFirst()) {
            probe.roll = UInt64((start * 1000).rounded())
            if PracticeBotPolicy.action(for: probe) == action { chance += end - start }
        }
        return chance
    }
}
