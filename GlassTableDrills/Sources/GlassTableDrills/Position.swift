// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import GlassTableEngine

/// Seats at an 8-max table, in preflop order of action.
///
/// **Lives in Drills, not Engine** — spec §8.4 put it in `GlassTableEngine`, but the
/// engine's stated job is "pure poker math, correctness-proven, release-mode gate"
/// and nothing here is math or used by the engine. Keeping it out also leaves
/// `git diff main -- GlassTableEngine` empty, so R1 never pays the slow release gate
/// for a table of seat names.
///
/// Names stay Latin per `decisions.md` §F — Korean players write the abbreviations.
public enum Position: String, CaseIterable, Sendable {
    case utg = "UTG", utg1 = "UTG+1", lj = "LJ", hj = "HJ"
    case co = "CO", btn = "BTN", sb = "SB", bb = "BB"

    /// Preflop: blinds are posted, so they act last.
    public static let preflopOrder: [Position] = allCases

    /// Postflop: the blinds act first, and the button acts last on every street.
    /// This inversion is the whole reason position is worth a drill.
    public static let postflopOrder: [Position] = [.sb, .bb, .utg, .utg1, .lj, .hj, .co, .btn]

    public var isBlind: Bool { self == .sb || self == .bb }

    /// How many seats still act after this one on the given street. The number a
    /// beginner has to feel before any range chart means anything.
    public func playersBehind(preflop: Bool) -> Int {
        let order = preflop ? Self.preflopOrder : Self.postflopOrder
        guard let i = order.firstIndex(of: self) else { return 0 }
        return order.count - 1 - i
    }

    /// Later position = more information = better. Compares on postflop order,
    /// because that is the order that holds for three of the four streets.
    public func actsAfter(_ other: Position) -> Bool {
        guard let a = Self.postflopOrder.firstIndex(of: self),
              let b = Self.postflopOrder.firstIndex(of: other) else { return false }
        return a > b
    }
}

/// One 포지션 spot: a seat, a street, and which of the two questions is asked.
public struct PositionSpot: Equatable {
    public enum Question: Equatable {
        /// "How many act after you?"
        case behind(Position, preflop: Bool)
        /// "Which of these two seats is better?" — better meaning acts later.
        case whichIsLater(Position, Position)
        /// After the flop, with only `stillIn` left besides you (in seat order):
        /// "How many of them act after you?" The third step's question (D53).
        case behindInHand(Position, stillIn: [Position])
    }
    public let question: Question

    public init(question: Question) { self.question = question }

    /// The provably correct answer: a count, or the index of the better seat (0 or 1).
    public var correctAnswer: Int {
        switch question {
        case let .behind(p, preflop): return p.playersBehind(preflop: preflop)
        case let .whichIsLater(a, b): return b.actsAfter(a) ? 1 : 0
        case let .behindInHand(p, stillIn): return stillIn.filter { $0.actsAfter(p) }.count
        }
    }
}

/// Who a marked seat is in a position question or its example.
public enum SeatMark: Equatable, Sendable {
    case you, stillIn, first, second

    public func label(in language: LearningLanguage) -> String {
        switch self {
        case .you: language.text("나", "You")
        case .stillIn: language.text("참여", "In")
        case .first: "A"
        case .second: "B"
        }
    }
}

extension PositionSpot {
    public var isPreflop: Bool {
        if case let .behind(_, preflop) = question { return preflop }
        return false
    }

    public var marks: [Position: SeatMark] {
        switch question {
        case let .behind(mine, _): return [mine: .you]
        case let .behindInHand(mine, stillIn):
            var marks = Dictionary(uniqueKeysWithValues: stillIn.map { ($0, SeatMark.stillIn) })
            marks[mine] = .you
            return marks
        case let .whichIsLater(a, b): return [a: .first, b: .second]
        }
    }
}

public enum PositionSpotGenerator {
    public static func spot(baseSeed: UInt64, index: Int, level: DrillLevel = .learn) -> PositionSpot {
        if level > .learn { return laterStep(baseSeed: baseSeed, index: index, level: level) }
        var rng = SplitMix64(seed: baseSeed
            &+ UInt64(bitPattern: Int64(index)) &* 0x9E37_79B9_7F4A_7C15)
        // Two thirds counting, one third comparison — the count is the load-bearing
        // skill, the comparison is the check that it generalised.
        if Int.random(in: 0..<3, using: &rng) < 2 {
            let seat = Position.allCases.randomElement(using: &rng)!
            return PositionSpot(question: .behind(seat, preflop: Bool.random(using: &rng)))
        }
        var a = Position.allCases.randomElement(using: &rng)!
        var b = Position.allCases.randomElement(using: &rng)!
        while b == a { b = Position.allCases.randomElement(using: &rng)! }
        // Stable ordering from the seed so the same index always renders the same way.
        if Int.random(in: 0..<2, using: &rng) == 1 { swap(&a, &b) }
        return PositionSpot(question: .whichIsLater(a, b))
    }

    /// Later steps deal from their own stream (D53). The second asks the same two
    /// questions, but half of its after-the-flop counts sit in a blind, where the order
    /// turns over. The third keeps only some players in after the flop and asks how
    /// many of them act after you.
    private static func laterStep(baseSeed: UInt64, index: Int, level: DrillLevel) -> PositionSpot {
        var rng = SplitMix64(seed: baseSeed
            &+ UInt64(level.rawValue) &* 0xD1B5_4A32_D192_ED03
            &+ UInt64(bitPattern: Int64(index)) &* 0x9E37_79B9_7F4A_7C15)
        if level == .sharp {
            let seat = Position.allCases.randomElement(using: &rng)!
            let count = Int.random(in: 1...4, using: &rng)
            let others = Position.allCases.filter { $0 != seat }.shuffled(using: &rng).prefix(count)
            return PositionSpot(question: .behindInHand(seat, stillIn: Position.allCases.filter(others.contains)))
        }
        if Int.random(in: 0..<3, using: &rng) < 2 {
            let preflop = Bool.random(using: &rng)
            let seat = !preflop && Bool.random(using: &rng)
                ? [Position.sb, .bb].randomElement(using: &rng)!
                : Position.allCases.randomElement(using: &rng)!
            return PositionSpot(question: .behind(seat, preflop: preflop))
        }
        var a = Position.allCases.randomElement(using: &rng)!
        var b = Position.allCases.randomElement(using: &rng)!
        while b == a { b = Position.allCases.randomElement(using: &rng)! }
        if Int.random(in: 0..<2, using: &rng) == 1 { swap(&a, &b) }
        return PositionSpot(question: .whichIsLater(a, b))
    }
}

public struct PositionReveal: Equatable {
    public let band: GradeBand
    public let answer: Int
    public let correct: Int
    public let whyText: String
}

public func gradePosition(answer: Int, spot: PositionSpot,
                          language: LearningLanguage = .korean) -> PositionReveal {
    let t = language.text
    let correct = spot.correctAnswer
    let act = correct == 1 ? "1 acts" : "\(correct) act"
    let why: [String]
    switch spot.question {
    case let .behind(p, preflop):
        let order = preflop ? Position.preflopOrder : Position.postflopOrder
        let after = order.drop(while: { $0 != p }).dropFirst()
        let seat = p.plainName(in: language)
        why = after.isEmpty
            ? ["\(seat): " + t(preflop ? "프리플랍 마지막이에요." : "플랍 이후 마지막이에요.",
                              preflop ? "last before the flop." : "last after the flop."),
               t("뒤에 아무도 없어요.", "Nobody acts after it.")]
            : ["\(seat): " + t("뒤에 \(correct)명이 있어요.", "\(act) after it."),
               after.map(\.rawValue).joined(separator: " · ")]
    case let .behindInHand(p, stillIn):
        let order = Position.postflopOrder.filter { $0 == p || stillIn.contains($0) }
            .map { $0 == p ? "\($0.rawValue) \(t("(나)", "(you)"))" : $0.rawValue }
            .joined(separator: " → ")
        let after = stillIn.filter { $0.actsAfter(p) }.map(\.rawValue).joined(separator: " · ")
        why = [after.isEmpty ? t("내가 마지막이라 뒤에 아무도 없어요.", "You act last, so nobody is after you.")
                             : t("내 뒤에 \(correct)명이 있어요: \(after)", "\(act) after you: \(after)"),
               t("플랍 이후 행동 순서예요.", "The order after the flop:"), order]
    case let .whichIsLater(a, b):
        let later = correct == 1 ? b : a
        why = ["\(later.plainName(in: language)): " + t("더 늦게 행동해요.", "acts later."),
               t("앞선 행동을 더 보고 결정할 수 있어요.", "You see more actions before deciding.")]
    }
    return PositionReveal(band: answer == correct ? .spotOn : .off,
                          answer: answer, correct: correct, whyText: why.joined(separator: "\n"))
}

extension Position {
    /// The seat's number, counted from the first to act before the flop.
    public var seatNumber: Int { (Self.allCases.firstIndex(of: self) ?? 0) + 1 }

    /// The beginner's name for the seat, broken over two lines where it is long.
    public func seatName(in language: LearningLanguage) -> String {
        switch self {
        case .utg: language.text("첫\n자리", "First\nseat")
        case .utg1: language.text("두 번째\n자리", "Second\nseat")
        case .lj: language.text("세 번째\n자리", "Third\nseat")
        case .hj: language.text("네 번째\n자리", "Fourth\nseat")
        case .co: language.text("딜러 앞\n자리", "Before\ndealer")
        case .btn: language.text("딜러", "Dealer")
        case .sb: language.text("스몰\n블라인드", "Small\nblind")
        case .bb: language.text("빅\n블라인드", "Big\nblind")
        }
    }

    /// Number and name on one line, e.g. "3 · Third seat".
    public func seatLabel(in language: LearningLanguage) -> String {
        "\(seatNumber) · " + seatName(in: language).replacingOccurrences(of: "\n", with: " ")
    }
}
