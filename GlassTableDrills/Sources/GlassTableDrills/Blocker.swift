// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import GlassTableEngine

/// "How many combos of X remain?" given removed (visible) cards.
/// Kinds used: .pair, .any, .suited; offsuit (any − suited) only from the second step
/// (D53), where the extra subtraction is the point. Ranks are always T–A (10...14).
public struct BlockerSpot: Equatable {
    public let rankA: Int          // for non-pairs, always the higher rank
    public let rankB: Int
    public let kind: ComboKind
    public let removed: [Card]
    public let count: Int

    /// "QQ", "AK", "AKs" — acronyms Latin per decisions.md §F.
    public var className: String {
        switch kind {
        case .pair: return rankName(rankA) + rankName(rankA)
        case .suited: return rankName(rankA) + rankName(rankB) + "s"
        case .offsuit: return rankName(rankA) + rankName(rankB) + "o"
        default: return rankName(rankA) + rankName(rankB)
        }
    }
    /// Unblocked baseline for the class — the stepper's starting value.
    public var baseline: Int {
        switch kind { case .pair: return 6; case .suited: return 4; case .offsuit: return 12; default: return 16 }
    }

    /// One exact two-card hand of this class, used to define "combo". It avoids the
    /// visible cards when it can, so the example is never one the next beat removes.
    var exampleCombo: [Card] {
        let spade = 3, heart = 2
        var candidates: [[Card]] = []
        for first in [spade, heart, 1, 0] {
            for second in [heart, spade, 1, 0] {
                let pairOK = kind == .pair ? first != second : true
                let suitOK = kind == .suited ? first == second : first != second
                guard pairOK, suitOK else { continue }
                candidates.append([Card(rank: rankA, suit: first), Card(rank: rankB, suit: second)])
            }
        }
        return candidates.first { $0.allSatisfy { !removed.contains($0) } } ?? candidates[0]
    }
}

/// T–A only; the generator never produces ranks below 10.
func rankName(_ r: Int) -> String { ["T", "J", "Q", "K", "A"][r - 10] }

/// Deterministic blocker questions. Same (baseSeed, index) → same spot.
public enum BlockerSpotGenerator {
    public static func spot(baseSeed: UInt64, index: Int, level: DrillLevel = .learn) -> BlockerSpot {
        var attempt = 0
        while true {
            // Later steps (D53) draw from their own stream, add different-suit hands
            // and show four to six cards.
            let later = level > .learn
            let seed = baseSeed
                &+ (later ? UInt64(level.rawValue) &* 0xD1B5_4A32_D192_ED03 : 0)
                &+ UInt64(bitPattern: Int64(index)) &* 0x9E37_79B9_7F4A_7C15
                &+ UInt64(attempt)
            var rng = SplitMix64(seed: seed)
            let roll = rng.next() % (later ? 4 : 3)
            var rankA = Int.random(in: 10...14, using: &rng)
            var rankB = rankA
            let kind: ComboKind
            if roll == 0 {
                kind = .pair
            } else {
                kind = roll == 1 ? .any : roll == 2 ? .suited : .offsuit
                repeat { rankB = Int.random(in: 10...14, using: &rng) } while rankB == rankA
                if rankB > rankA { swap(&rankA, &rankB) }
            }
            let k = Int.random(in: later ? 4...6 : 2...4, using: &rng)
            let removed = Array(Deck.all.shuffled(using: &rng)[0..<k])
            // The answer must differ from the baseline: ≥1 removed card hits the class.
            guard removed.contains(where: { $0.rank == rankA || $0.rank == rankB }) else {
                attempt += 1
                continue
            }
            return BlockerSpot(rankA: rankA, rankB: rankB, kind: kind, removed: removed,
                               count: comboCount(rankA: rankA, rankB: rankB, kind: kind,
                                                 removed: Set(removed)))
        }
    }
}

public struct BlockerReveal: Equatable {
    public let band: GradeBand
    public let estimate: Int
    public let count: Int
    public let whyText: String
}

/// Same bands as the Outs drill: exact = 정확, ±2 = 근접, else = 빗나감.
public func gradeBlocker(estimate: Int, spot: BlockerSpot,
                         language: LearningLanguage = .korean) -> BlockerReveal {
    BlockerReveal(
        band: gradeEstimate(user: Double(estimate), correct: Double(spot.count),
                            closeWithin: 2, spotOnWithin: 0),
        estimate: estimate, count: spot.count, whyText: whyText(for: spot, language: language))
}

func whyText(for spot: BlockerSpot, language: LearningLanguage = .korean) -> String {
    let removedSet = Set(spot.removed)
    func left(_ rank: Int) -> Int {
        (0...3).filter { !removedSet.contains(Card(rank: rank, suit: $0)) }.count
    }
    let na = left(spot.rankA)
    func cards(_ count: Int, _ rank: Int) -> String { DrillTerms.count(count, " \(rankName(rank)) cards") }
    let combinations = DrillTerms.count(spot.count, " combinations")
    switch spot.kind {
    case .pair:
        if language == .english { return "\(cards(na, spot.rankA)) \(na == 1 ? "remains" : "remain"): \(na) × \(na - 1) ÷ 2 = \(combinations)." }
        return "\(rankName(spot.rankA)) \(na)장 남음 → \(na)×\(na - 1)÷2 = \(spot.count) 콤보"
    case .suited:
        if language == .english { return "\(DrillTerms.count(spot.count, " suits")) still \(spot.count == 1 ? "has" : "have") both ranks: \(combinations)." }
        return "양쪽 다 남은 무늬 \(spot.count)개 = \(spot.count) 콤보"
    case .offsuit:
        let nb = left(spot.rankB)
        let suited = na * nb - spot.count
        if language == .english {
            return "\(cards(na, spot.rankA)) × \(cards(nb, spot.rankB)) = \(na * nb), less \(suited) with the same suit = \(combinations)."
        }
        return "\(rankName(spot.rankA)) \(na)장 × \(rankName(spot.rankB)) \(nb)장 = \(na * nb), 같은 무늬 \(suited)개를 빼면 \(spot.count) 콤보"
    default:
        if language == .english { return "\(cards(na, spot.rankA)) × \(cards(left(spot.rankB), spot.rankB)) = \(combinations)." }
        return "\(rankName(spot.rankA)) \(na)장 × \(rankName(spot.rankB)) \(left(spot.rankB))장 = \(spot.count) 콤보"
    }
}
