// Copyright (c) 2026 Michael Ju (github.com/mhju0)

public struct EquityResult {
    public let wins: Int
    public let ties: Int
    public let total: Int
    public var equity: Double {
        total == 0 ? 0 : (Double(wins) + Double(ties) / 2.0) / Double(total)
    }
}

/// Exact heads-up equity by enumerating every completion of the board to 5 cards.
/// `board` may hold 0–5 known community cards.
public func exactEquityHeadsUp(hero: [Card], villain: [Card], board: [Card]) -> EquityResult {
    precondition(hero.count == 2 && villain.count == 2)
    let need = 5 - board.count
    precondition(need >= 0)

    // A complete board needs no deck at all. Building one — a 9-card Set plus a
    // 52-card filter — cost more than the two evaluations it was setting up for, and
    // this is the path `equityVsRange` walks once per villain combo.
    if need == 0 {
        var seven = hero + board
        let h = evaluate7(seven)
        seven[0] = villain[0]; seven[1] = villain[1]
        let v = evaluate7(seven)
        return EquityResult(wins: h > v ? 1 : 0, ties: h == v ? 1 : 0, total: 1)
    }

    var known = 0 as UInt64
    for c in hero + villain + board { known |= 1 << UInt64(c.rank * 4 + c.suit) }
    let remaining = Deck.all.filter { known & (1 << UInt64($0.rank * 4 + $0.suit)) == 0 }

    // One buffer each, refilled per completion, rather than three fresh arrays.
    var heroSeven = hero + board + [Card](repeating: hero[0], count: need)
    var villainSeven = villain + board + [Card](repeating: hero[0], count: need)
    let tail = 2 + board.count

    var wins = 0, ties = 0, total = 0
    forEachCombination(of: remaining, choose: need) { completion in
        for i in 0..<need {
            heroSeven[tail + i] = completion[i]
            villainSeven[tail + i] = completion[i]
        }
        let h = evaluate7(heroSeven)
        let v = evaluate7(villainSeven)
        if h > v { wins += 1 } else if h == v { ties += 1 }
        total += 1
    }
    return EquityResult(wins: wins, ties: ties, total: total)
}

/// Exact heads-up equity of `hero` against each combo in `villainCombos`: the same
/// numbers as `exactEquityHeadsUp` per combo, in the same order. Hero's key for a
/// completion does not depend on the villain, so each completion is scored for hero
/// once and shared; a flop range costs 1,081 hero evaluations plus one villain pass
/// per combo, instead of two evaluations per completion per combo.
/// Combos must not share a card with `hero` or `board`.
public func exactEquitiesHeadsUp(hero: [Card], villainCombos: [[Card]],
                                 board: [Card]) -> [Double] {
    exactEquitiesHeadsUp(hero: hero, villainCombos: villainCombos, board: board, isCancelled: { false }) ?? []
}

/// Returns nil when cancelled. Every returned equity matches its input combo.
public func exactEquitiesHeadsUp(hero: [Card], villainCombos: [[Card]], board: [Card],
                                 isCancelled: () -> Bool) -> [Double]? {
    precondition(hero.count == 2)
    let need = 5 - board.count
    precondition(need >= 0)
    guard !isCancelled() else { return nil }
    var equities: [Double] = []
    equities.reserveCapacity(villainCombos.count)
    if need == 0 {
        for combo in villainCombos {
            guard !isCancelled() else { return nil }
            equities.append(exactEquityHeadsUp(hero: hero, villain: combo, board: board).equity)
        }
        return isCancelled() ? nil : equities
    }

    @inline(__always) func bit(_ c: Card) -> UInt64 { 1 << UInt64(c.rank * 4 + c.suit) }
    var known = 0 as UInt64
    for c in hero + board { known |= bit(c) }
    let remaining = Deck.all.filter { known & bit($0) == 0 }

    // Every completion once: its cards (flat, `need` per completion), their mask, and
    // hero's key.
    var runoutCards: [Card] = [], runoutMasks: [UInt64] = [], heroKeys: [Int] = []
    var seven = hero + board + [Card](repeating: hero[0], count: need)
    let tail = 2 + board.count
    forEachCombination(of: remaining, choose: need) { completion in
        var mask = 0 as UInt64
        for i in 0..<need {
            seven[tail + i] = completion[i]
            mask |= bit(completion[i])
            runoutCards.append(completion[i])
        }
        runoutMasks.append(mask)
        heroKeys.append(evaluate7(seven))
    }

    // Completions that use a villain card are skipped, which leaves exactly the set
    // `exactEquityHeadsUp` enumerates for that combo.
    for v in villainCombos {
        guard !isCancelled() else { return nil }
        precondition(v.count == 2)
        seven[0] = v[0]; seven[1] = v[1]
        let dead = bit(v[0]) | bit(v[1])
        var wins = 0, ties = 0, total = 0
        for r in heroKeys.indices where runoutMasks[r] & dead == 0 {
            for i in 0..<need { seven[tail + i] = runoutCards[r * need + i] }
            let h = heroKeys[r], vk = evaluate7(seven)
            if h > vk { wins += 1 } else if h == vk { ties += 1 }
            total += 1
        }
        equities.append(EquityResult(wins: wins, ties: ties, total: total).equity)
    }
    return isCancelled() ? nil : equities
}

/// Fixed-seed Monte Carlo equity: sample `iterations` random board completions.
/// Deterministic for a given `seed` (partial Fisher–Yates over the remaining deck).
public func monteCarloEquityHeadsUp(hero: [Card], villain: [Card], board: [Card],
                                    iterations: Int, seed: UInt64) -> EquityResult {
    precondition(hero.count == 2 && villain.count == 2)
    var known = 0 as UInt64
    for c in hero + villain + board { known |= 1 << UInt64(c.rank * 4 + c.suit) }
    var deck = Deck.all.filter { known & (1 << UInt64($0.rank * 4 + $0.suit)) == 0 }
    let need = 5 - board.count
    var rng = SplitMix64(seed: seed)

    var heroSeven = hero + board + [Card](repeating: hero[0], count: need)
    var villainSeven = villain + board + [Card](repeating: hero[0], count: need)
    let tail = 2 + board.count

    var wins = 0, ties = 0
    for _ in 0..<iterations {
        // Partial shuffle: draw `need` cards to the front.
        for i in 0..<need {
            let j = Int(rng.next() % UInt64(deck.count - i)) + i
            deck.swapAt(i, j)
            heroSeven[tail + i] = deck[i]
            villainSeven[tail + i] = deck[i]
        }
        let h = evaluate7(heroSeven)
        let v = evaluate7(villainSeven)
        if h > v { wins += 1 } else if h == v { ties += 1 }
    }
    return EquityResult(wins: wins, ties: ties, total: iterations)
}

/// Hero's equity averaged over a villain range (a list of 2-card combos).
/// Combos colliding with hero's cards or the board are skipped.
public func equityVsRange(hero: [Card], villainCombos: [[Card]], board: [Card]) -> Double {
    var blocked = 0 as UInt64
    for c in hero + board { blocked |= 1 << UInt64(c.rank * 4 + c.suit) }
    @inline(__always) func isBlocked(_ c: Card) -> Bool {
        blocked & (1 << UInt64(c.rank * 4 + c.suit)) != 0
    }

    // Complete board: hero's key is fixed across every villain combo, so hoist it and
    // compare against one villain evaluation per combo instead of two.
    if board.count == 5 {
        let heroKey = evaluate7(hero + board)
        var seven = hero + board
        var sum = 0.0, n = 0
        for combo in villainCombos {
            if isBlocked(combo[0]) || isBlocked(combo[1]) { continue }
            seven[0] = combo[0]; seven[1] = combo[1]
            let v = evaluate7(seven)
            sum += heroKey > v ? 1 : (heroKey == v ? 0.5 : 0)
            n += 1
        }
        return n == 0 ? 0 : sum / Double(n)
    }

    var sum = 0.0, n = 0
    for combo in villainCombos {
        if isBlocked(combo[0]) || isBlocked(combo[1]) { continue }
        sum += exactEquityHeadsUp(hero: hero, villain: combo, board: board).equity
        n += 1
    }
    return n == 0 ? 0 : sum / Double(n)
}

/// Invoke `body` once per k-combination of `items` (no allocation of the full list).
func forEachCombination(of items: [Card], choose k: Int, _ body: ([Card]) -> Void) {
    if k == 0 { body([]); return }
    let n = items.count
    if k > n { return }
    var idx = Array(0..<k)
    var buf = [Card](repeating: items[0], count: k)
    while true {
        for i in 0..<k { buf[i] = items[idx[i]] }
        body(buf)
        // advance indices (lexicographic)
        var i = k - 1
        while i >= 0 && idx[i] == n - k + i { i -= 1 }
        if i < 0 { break }
        idx[i] += 1
        for j in (i+1)..<k { idx[j] = idx[j-1] + 1 }
    }
}

/// One opponent's possible hands. Positive, finite weights need not sum to 1.
public struct WeightedRange: Equatable, Sendable {
    public let combos: [[Card]]
    public let weights: [Double]

    public init(combos: [[Card]], weights: [Double]) {
        precondition(combos.count == weights.count && combos.allSatisfy { $0.count == 2 })
        self.combos = combos
        self.weights = weights
    }
}

/// Hero's share of the pot against every opponent at once, by fixed-seed sampling: each
/// sample draws one hand per opponent by weight (redrawing when two share a card) and
/// a board completion, then splits ties evenly. With one opponent this is heads-up
/// equity against a weighted range. Deterministic for a given `seed`.
/// Returns nil when cancelled or the requested sample size cannot be drawn within
/// the attempt cap. An empty range or too few cards to complete the board returns nil.
public func monteCarloEquityMultiway(hero: [Card], opponents: [WeightedRange], board: [Card],
                                     samples: Int, seed: UInt64, isCancelled: () -> Bool = { false }) -> Double? {
    precondition(hero.count == 2 && board.count <= 5 && !opponents.isEmpty)
    @inline(__always) func bit(_ c: Card) -> UInt64 { 1 << UInt64(c.rank * 4 + c.suit) }
    var known = 0 as UInt64
    for c in hero + board { known |= bit(c) }
    let deck = Deck.all.filter { known & bit($0) == 0 }
    let need = 5 - board.count
    guard !isCancelled(), samples > 0, known.nonzeroBitCount == hero.count + board.count,
          opponents.count <= (deck.count - need) / 2 else { return nil }
    // Drawable hands only, with running weight totals for a binary-search draw.
    var hands: [[[Card]]] = [], masks: [[UInt64]] = [], totals: [[Double]] = []
    for range in opponents {
        var h: [[Card]] = [], m: [UInt64] = [], weights: [Double] = []
        for (combo, weight) in zip(range.combos, range.weights) where weight.isFinite && weight > 0 {
            let mask = bit(combo[0]) | bit(combo[1])
            guard mask & known == 0, combo[0] != combo[1] else { continue }
            h.append(combo); m.append(mask); weights.append(weight)
        }
        guard let scale = weights.max() else { return nil }
        var running = 0.0
        let cumulative = weights.map {
            running += $0 / scale
            return running
        }
        hands.append(h); masks.append(m); totals.append(cumulative)
    }
    var rng = SplitMix64(seed: seed)
    func draw(_ i: Int) -> Int {
        let total = totals[i][totals[i].count - 1]
        let target = Double(rng.next() >> 11) / Double(1 << 53) * total
        var lo = 0, hi = totals[i].count - 1
        while lo < hi {
            let mid = (lo + hi) / 2
            if totals[i][mid] > target { hi = mid } else { lo = mid + 1 }
        }
        return lo
    }

    var heroSeven = hero + board + [Card](repeating: hero[0], count: need)
    var otherSeven = heroSeven
    var runout = [Card](repeating: hero[0], count: need)
    var pool = deck
    var picks = [Int](repeating: 0, count: opponents.count)
    let tail = 2 + board.count
    var score = 0.0, taken = 0, attempts = 0
    // Bounded so ranges that nearly always collide cannot spin forever.
    let attemptCap = min(samples, Int.max / 20) * 20
    while taken < samples && attempts < attemptCap {
        attempts += 1
        if attempts.isMultiple(of: 64), isCancelled() { return nil }
        var dead = 0 as UInt64
        var clash = false
        for i in opponents.indices {
            picks[i] = draw(i)
            let mask = masks[i][picks[i]]
            if dead & mask != 0 { clash = true; break }
            dead |= mask
        }
        if clash { continue }
        if need > 0 {
            var live = 0
            for c in deck where dead & bit(c) == 0 { pool[live] = c; live += 1 }
            for i in 0..<need {
                let j = Int(rng.next() % UInt64(live - i)) + i
                pool.swapAt(i, j)
                runout[i] = pool[i]
                heroSeven[tail + i] = pool[i]
            }
        }
        let heroKey = evaluate7(heroSeven)
        var best = heroKey, tied = 1, heroBest = true
        for i in opponents.indices {
            let combo = hands[i][picks[i]]
            otherSeven[0] = combo[0]; otherSeven[1] = combo[1]
            for k in 0..<need { otherSeven[tail + k] = runout[k] }
            let key = evaluate7(otherSeven)
            if key > best { best = key; tied = 1; heroBest = false }
            else if key == best { tied += 1 }
        }
        if heroBest { score += 1 / Double(tied) }
        taken += 1
    }
    return taken == samples && !isCancelled() ? score / Double(taken) : nil
}
