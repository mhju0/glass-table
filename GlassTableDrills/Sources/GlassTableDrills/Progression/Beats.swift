// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import GlassTableEngine

/// What the board shows during one beat.
public enum BeatFocus: Equatable, Sendable {
    /// No cards — a text-only concept (포지션, 팟 계산, EV 계산).
    case none
    /// The hero / villain / board rows, with `highlight` glowing and the rest dimmed.
    case table
    /// A countable grid laid out to be counted, which is the whole point of the
    /// beat the user described: "show them in a layout where it's easily countable".
    case grid([Card])
    /// The 13×13 range grid, optionally ringing one class. A range beat with no
    /// visual is a wall of text about a picture the user cannot see.
    case rangeGrid(HandRange, highlight: HandClass?)
    /// The betting history, with `lit` emphasised. For a range read this *is* the
    /// board — it is the only evidence there is — so a read beat must never fall back
    /// to `.none` and leave the felt empty.
    case actionList([String], lit: Int?)
    /// One or two labelled bucket distributions, as stacked bars. A postflop range
    /// question's answer *is* the distribution — "A-high boards favour the opener" is
    /// only visible as one — so a single percentage would be the lesson's summary
    /// rather than the lesson.
    case buckets([BucketBar])
    /// The three-band defending chart vs one opener, hero's class ringed — rendered
    /// by the same grid the 테이블's 차트 보기 uses, so they can never drift.
    case defendChart(opener: Position, highlight: HandClass?)
    /// The eight-seat table, with the seats the example talks about marked and one of them lit.
    case seats(preflop: Bool, marks: [Position: SeatMark], active: Position?)
}

/// One labelled distribution in a `.buckets` beat.
public struct BucketBar: Equatable, Sendable {
    public let label: String
    public let distribution: RangeOnBoard
    public init(label: String, distribution: RangeOnBoard) {
        self.label = label; self.distribution = distribution
    }
}

/// One tap of a worked example (spec §5.2).
///
/// The board is the teaching surface and the text is the caption, never the other way
/// round. Everything here is *derived from the spot*, so a script runs on any
/// generated spot rather than only on an authored one.
public struct Beat: Equatable, Sendable {
    public let caption: String
    /// The short payload the beat exists to deliver — a hand name, a card, a count.
    /// Rendered as the largest thing in the sheet, because the caption is only its
    /// label: "지금 내 패" is not the lesson, "10 하이" is.
    public let value: String?
    public let detail: String?
    public let focus: BeatFocus
    public let highlight: [Card]
    /// Struck through **in place** rather than removed: seeing what was taken away,
    /// and why, is the lesson.
    public let struck: [Card]

    public init(_ caption: String, value: String? = nil, detail: String? = nil,
                focus: BeatFocus = .none,
                highlight: [Card] = [], struck: [Card] = []) {
        self.caption = caption; self.value = value; self.detail = detail
        self.focus = focus; self.highlight = highlight
        self.struck = struck
    }
}

/// Templated worked examples, one script per concept.
///
/// Each step carries both languages side by side. They used to live in two scripts, and
/// the two drifted apart in meaning, length and even step values.
///
/// Nothing here asserts a fact the spot does not carry. In particular the outs script
/// only says "flush" when the spot actually holds four to a suit, because
/// `OutsSpotGenerator.excludedCards` is a flush-draw heuristic and is empty otherwise.
public enum BeatScript {

    // MARK: 쇼다운

    /// Opens on the finished hand with every card face up, then reads each player's
    /// best five before comparing them. A beginner learns one read at a time; replaying
    /// the turn first asked them to read two boards before they had read one.
    public static func showdown(_ s: ShowdownSpot, language: LearningLanguage = .korean) -> [Beat] {
        let t = language.text
        let mine = bestFiveCards(s.hero + s.board), theirs = bestFiveCards(s.villain + s.board)
        // Shares `showdownWhy` with the reveal, so both get the same particle
        // agreement and the same kicker sentence when the two hands share a name.
        let ending: Beat
        switch s.winner {
        case 0:
            ending = Beat(t("내가 이겨요", "You win"),
                          detail: showdownWhy(winner: s.heroBest, loser: s.villainBest, spot: s,
                                              heroWon: true, language: language),
                          focus: .table, highlight: mine)
        case 1:
            ending = Beat(t("상대가 이겨요", "Your opponent wins"),
                          detail: showdownWhy(winner: s.villainBest, loser: s.heroBest, spot: s,
                                              heroWon: false, language: language),
                          focus: .table, highlight: theirs)
        default:
            ending = Beat(t("무승부예요", "It's a tie"), detail: showdownTieWhy(s, language: language),
                          focus: .table, highlight: showdownBoardPlays(s) ? s.board : [])
        }
        return [
            Beat(t("카드를 모두 공개했어요", "All cards are face up"),
                 detail: t("공용 카드 5장과 각자 2장. 7장 중 가장 좋은 5장으로 겨뤄요.",
                           "Five shared cards and two each. The best five of seven wins."),
                 focus: .table),
            Beat(t("내 패", "Your hand"), value: DrillTerms.hand(s.heroBest, in: language),
                 focus: .table, highlight: mine),
            Beat(t("상대 패", "Opponent's hand"), value: DrillTerms.hand(s.villainBest, in: language),
                 focus: .table, highlight: theirs),
            ending,
        ]
    }

    // MARK: 아웃

    public static func outs(_ s: OutsSpot, language: LearningLanguage = .korean) -> [Beat] {
        let t = language.text
        let unseen = 52 - Set(s.hero + s.villain + s.board).count
        // A 4-flush is the only draw shape the spot can prove it has: `excluded` is
        // non-empty exactly when hero holds four to a suit.
        let flushSuit = s.excluded.first?.suit
        let suitOuts = flushSuit.map { suit in s.outs.filter { $0.suit == suit } } ?? []
        let otherOuts = flushSuit.map { suit in s.outs.filter { $0.suit != suit } } ?? s.outs
        let allOuts = s.outs.sorted(by: byRank)

        var beats = [
            Beat(t("리버 한 장이 남았어요", "One card left: the river"),
                 detail: t("마지막 한 장이 승부를 정해요.",
                           "The last shared card decides the hand."),
                 focus: .table),
            Beat(t("내 카드", "Your cards"), focus: .table, highlight: s.hero),
            Beat(t("상대 카드", "Opponent's cards"), detail: currentOutsSituation(s, language: language),
                 focus: .table, highlight: s.villain),
        ]

        if let suit = flushSuit {
            let inHand = s.hero.filter { $0.suit == suit }
            let onBoard = s.board.filter { $0.suit == suit }
            let mine = inHand + onBoard
            let remaining = (suitOuts + s.excluded).sorted(by: byRank)
            // 13 minus every card of that suit already visible. Villain's cards are
            // face-up in this drill, so they count too: otherwise the subtraction
            // shown to the user would not reconcile with the grid below it.
            let theirs = s.villain.filter { $0.suit == suit }.count
            let seen = mine.count + theirs
            let ko = DrillTerms.suit(suit, in: .korean), en = DrillTerms.suit(suit, in: .english)
            let names = s.excluded.map(\.display).joined(separator: "·")

            beats.append(Beat(inHand.isEmpty ? t("보드에 \(ko) \(onBoard.count)장이 깔렸어요", "The board has \(onBoard.count) \(en)")
                                             : t("\(ko) \(mine.count)장이 모였어요", "You have \(mine.count) \(en)"),
                              detail: t("한 장만 더 오면 플러시예요.", "One more makes a flush."),
                              focus: .table, highlight: mine))
            beats.append(Beat(t("남은 \(ko) \(remaining.count)장", "\(remaining.count) \(en) are left"),
                              detail: t("\(KO.topic(ko)) 모두 13장이에요. 내 손에 \(inHand.count)장, 보드에 \(onBoard.count)장"
                                        + (theirs > 0 ? ", 상대에게 \(theirs)장" : "")
                                        + " 있어서 13 − \(seen) = \(13 - seen)장이 남아요.",
                                        "There are 13 \(en). You hold \(inHand.count), the board has \(onBoard.count)"
                                        + (theirs > 0 ? ", your opponent \(theirs)" : "")
                                        + ", so 13 − \(seen) = \(13 - seen) are left."),
                              focus: .grid(remaining)))
            let leaveOut = s.excluded.count < 3 ? t("그런데 \(KO.topic(names)) 빼야 해요", "But leave out \(names)")
                : suitOuts.isEmpty ? t("그런데 \(KO.topic(ko)) 모두 빼야 해요", "But leave out every \(en.dropLast())")
                : t("그런데 그중 \(s.excluded.count)장은 빼야 해요", "But leave out \(s.excluded.count) of them")
            beats.append(Beat(leaveOut,
                              detail: excludedRiverReasons(s, language: language),
                              focus: .grid(remaining), struck: s.excluded))
            if suitOuts.isEmpty {
                beats.append(Beat(t("이기는 건 다른 무늬 \(otherOuts.count)장이에요",
                                    otherOuts.count == 1 ? "1 card in another suit wins"
                                        : "\(otherOuts.count) cards in other suits win"),
                                  detail: t("이 판은 플러시로는 이길 수 없어요.", "A flush cannot win this hand."),
                                  focus: .grid(allOuts)))
            } else if !otherOuts.isEmpty {
                beats.append(Beat(t("다른 무늬 아웃도 \(otherOuts.count)장 있어요",
                                    otherOuts.count == 1 ? "1 more out in another suit"
                                        : "\(otherOuts.count) more outs in other suits"),
                                  detail: t("플러시 말고도 이기는 방법이 있어요.", "A flush is not your only way to win."),
                                  focus: .grid(allOuts)))
            }
        } else {
            beats.append(Beat(t("나를 이기게 해 주는 카드", "Cards that make you win"),
                              detail: t("이 중 한 장이 리버에 오면 단독으로 이겨요.",
                                        "One of these on the river wins outright."),
                              focus: .grid(allOuts)))
        }

        let percent = Int(s.improvementPct)
        beats.append(Beat(t("이기는 리버 카드", "Winning river cards"),
                          value: t("\(s.outCount)장", DrillTerms.count(s.outCount, " cards")),
                          detail: t("남은 \(unseen)장 중 \(s.outCount)장이에요. 한 장을 약 2%로 어림하면 "
                                    + "\(s.outCount) × 2 = 약 \(percent)%예요. 이 어림법을 룰 오브 2라고 해요.",
                                    "\(s.outCount) of the \(unseen) unseen cards. Count each as about 2%: "
                                    + "\(s.outCount) × 2 = about \(percent)%. That's the rule of 2."),
                          focus: .grid(allOuts)))
        return beats
    }

    // MARK: 팟 계산

    /// Each action step's detail ends in "= the new pot": the worked example hides that
    /// result once and asks for it.
    public static func potMath(_ s: PotMathSpot, language: LearningLanguage = .korean) -> [Beat] {
        let t = language.text
        func chips(_ n: Int) -> String { t("\(n)칩", DrillTerms.count(n, " chips")) }
        func name(_ actor: PotMathSpot.Actor) -> String { DrillTerms.actor(actor, in: language) }

        var pot = 0
        var beats = [Beat(t("새로 들어온 칩만 더해요", "Add only the new chips"),
                          detail: t("스몰 블라인드(SB)와 빅 블라인드(BB)부터 시작해요. 폴드해도 이미 낸 칩은 팟에 남아요.",
                                    "Start with the small blind (SB) and big blind (BB). Folded chips stay in the pot."))]
        for action in s.actions {
            let before = pot
            switch action {
            case let .blinds(sb, bb):
                pot += sb + bb
                beats.append(Beat(t("블라인드", "Blinds"), value: "\(chips(sb)) + \(chips(bb))",
                                  detail: t("팟 \(chips(pot))", "Pot: \(chips(pot))")))
            case let .bet(actor, n):
                pot += n
                beats.append(Beat(t("\(name(actor)) 벳", "\(name(actor)) bets"), value: "+\(chips(n))",
                                  detail: "\(before) + \(n) = \(chips(pot))"))
            case let .call(actor, n):
                pot += n
                beats.append(Beat(t("\(name(actor)) 콜", "\(name(actor)) calls"), value: "+\(chips(n))",
                                  detail: "\(before) + \(n) = \(chips(pot))"))
            case let .raiseTo(actor, total, alreadyIn):
                let added = total - alreadyIn
                pot += added
                let sum = "\(before) + \(added) = \(chips(pot))"
                beats.append(Beat(t("\(name(actor)) 총 \(total)칩으로 레이즈", "\(name(actor)) raises to \(total)"),
                                  value: "+\(chips(added))",
                                  detail: alreadyIn == 0
                                      ? t("새로 \(added)칩을 넣어요: \(sum)", "\(added) new chips go in: \(sum)")
                                      : t("이미 낸 \(alreadyIn)칩은 다시 세지 않아요.\n추가 \(added)칩: \(sum)",
                                          "Don't count the \(alreadyIn) already in again.\n\(added) new chips: \(sum)")))
            }
        }
        switch s.question {
        case .potNow:
            beats.append(Beat(t("지금 팟", "Pot now"), value: chips(s.pot)))
        case let .fractionOfPot(fraction):
            let percent = Int((fraction * 100).rounded())
            beats.append(Beat(t("지금 팟의 \(percent)%", "\(percent)% of the pot"), value: chips(s.correctAnswer),
                              detail: t("\(s.pot) × \(percent)%를 칩 1개 단위로 반올림해요.",
                                        "\(s.pot) × \(percent)%, rounded to the nearest chip.")))
        }
        return beats
    }

    // MARK: 포지션

    public static func position(_ s: PositionSpot, language: LearningLanguage = .korean) -> [Beat] {
        let t = language.text
        let preflop = s.isPreflop
        func table(lit: Position?) -> BeatFocus { .seats(preflop: preflop, marks: s.marks, active: lit) }
        func seat(_ p: Position) -> String { t("\(p.seatNumber)번 자리", "Seat \(p.seatNumber)") }
        func seats(_ all: [Position]) -> String {
            if all.count == 1 { return seat(all[0]) }
            let numbers = all.map { "\($0.seatNumber)" }.joined(separator: " · ")
            return t("\(numbers)번 자리", "Seats \(numbers)")
        }
        let order = Beat(preflop ? t("플랍 전 행동 순서예요", "The order before the flop")
                                 : t("플랍 이후 행동 순서예요", "The order after the flop"),
                         detail: (preflop ? Position.preflopOrder : Position.postflopOrder)
                            .map { "\($0.seatNumber)" }.joined(separator: " → "),
                         focus: .seats(preflop: preflop, marks: [:], active: nil))
        func behind(_ after: [Position], _ mine: Position) -> Beat {
            Beat(t("내 뒤에 남은 사람", "Players after you"), value: t("\(after.count)명", "\(after.count)"),
                 detail: after.isEmpty ? t("뒤에 아무도 없어요. 내가 마지막이에요.", "No one is left after you. You act last.")
                                       : seats(after),
                 focus: table(lit: mine))
        }
        switch s.question {
        case let .behind(p, preflop):
            let all = preflop ? Position.preflopOrder : Position.postflopOrder
            return [
                order,
                Beat(t("내 자리", "Your seat"), value: seat(p),
                     detail: preflop ? t("플랍 전에는 블라인드가 마지막에 행동해요.", "Before the flop, the blinds act last.")
                                     : t("플랍 이후에는 블라인드가 먼저 행동해요.", "After the flop, the blinds act first."),
                     focus: table(lit: p)),
                behind(Array(all.drop(while: { $0 != p }).dropFirst()), p),
                preflop
                    ? Beat(t("뒤에 많이 남을수록 패를 줄여요", "More behind, fewer hands"),
                           detail: t("누군가 좋은 패를 들고 있기 쉬워요.", "Someone is likelier to hold a strong hand."),
                           focus: table(lit: p))
                    : Beat(t("뒤에 적게 남을수록 유리해요", "Fewer behind is better"),
                           detail: t("상대의 행동을 더 많이 보고 정해요.", "You decide after seeing more players act."),
                           focus: table(lit: p)),
            ]
        case let .behindInHand(p, stillIn):
            return [
                order,
                Beat(t("남은 상대", "Still in"), value: seats(stillIn),
                     detail: t("폴드한 자리는 세지 않아요.", "Folded seats don't count."), focus: table(lit: p)),
                behind(stillIn.filter { $0.actsAfter(p) }, p),
            ]
        case let .whichIsLater(a, b):
            return [
                order,
                Beat(t("자리 비교", "Compare seats"),
                     value: t("\(a.seatNumber)번과 \(b.seatNumber)번", "Seats \(a.seatNumber) and \(b.seatNumber)"),
                     detail: t("순서에서 더 뒤에 있는 자리를 찾아요.", "Find the one further back in the order."),
                     focus: table(lit: nil)),
                Beat(t("더 늦은 자리", "Later seat"), value: seat(b.actsAfter(a) ? b : a),
                     detail: t("상대의 행동을 먼저 보고 정할 수 있어요.", "It sees the other player act first."),
                     focus: table(lit: b.actsAfter(a) ? b : a)),
            ]
        }
    }

    // MARK: 콤보

    public static func combos(_ s: BlockerSpot, language: LearningLanguage = .korean) -> [Beat] {
        let t = language.text
        let example = s.exampleCombo.map(\.display).joined(separator: " ")
        let meaning: String, count: String
        switch s.kind {
        case .pair:
            let rank = rankLabel(s.rankA)
            meaning = t("\(KO.topic(s.className)) \(rank) 두 장이라는 뜻이에요.", "\(s.className) means two \(rank)s.")
            count = t("페어는 4장 중 2장을 고르니 6콤보예요.", "A pair picks 2 of 4 cards: 6 combos.")
        case .suited:
            meaning = t("\(s.className)의 s는 두 장의 무늬가 같다는 뜻이에요.", "The s in \(s.className) means same suit.")
            count = t("무늬마다 하나씩이라 4콤보예요.", "One for each suit: 4 combos.")
        case .offsuit:
            meaning = t("\(s.className)의 o는 두 장의 무늬가 다르다는 뜻이에요.", "The o in \(s.className) means different suits.")
            count = t("무늬가 다른 짝만 세면 4 × 3 = 12콤보예요.", "Only different suits: 4 × 3 = 12 combos.")
        default:
            meaning = t("\(KO.topic(s.className)) 두 장의 무늬를 가리지 않아요.", "\(s.className) allows any two suits.")
            count = t("4장과 4장을 짝지으면 4 × 4 = 16콤보예요.", "4 cards with 4 cards: 4 × 4 = 16 combos.")
        }
        return [
            Beat(t("\(s.className)에는 콤보가 여러 개 있어요", "\(s.className) covers several combos"),
                 detail: meaning + " " + t("\(example)처럼 무늬까지 정하면 콤보 하나예요.",
                                           "With exact suits, \(example) is one combo."),
                 focus: .grid(s.exampleCombo)),
            Beat(t("보이는 카드를 빼기 전", "Before taking out visible cards"),
                 value: t("\(s.className) · \(s.baseline)콤보", "\(s.className) · \(s.baseline) combos"), detail: count),
            Beat(t("이 카드들이 보여요", "These cards are visible"),
                 value: s.removed.map(\.display).joined(separator: " · "),
                 focus: .grid(s.removed), highlight: s.removed),
            Beat(t("보이는 카드는 상대가 가질 수 없어요", "No one else can hold a visible card"),
                 detail: t("그만큼 콤보가 줄어요.", "So fewer combos are left.")),
            Beat(t("남은 콤보", "Combos left"), value: t("\(s.count)콤보", DrillTerms.count(s.count, " combos")),
                 detail: whyText(for: s, language: language)),
        ]
    }

    // MARK: 팟 오즈 · MDF

    public static func potOdds(_ s: BetSpot, language: LearningLanguage = .korean) -> [Beat] {
        let t = language.text
        func chips(_ n: Int) -> String { t("\(n)칩", DrillTerms.count(n, " chips")) }
        return [
            Beat(t("콜 가격", "Price of the call"), value: chips(s.bet),
                 detail: t("상대가 \(s.bet)칩을 벳해서 콜하는 데도 \(s.bet)칩이 들어요. 벳 전 팟은 \(s.pot)칩이었어요.",
                           "They bet \(s.bet), so calling costs \(s.bet) too. The pot was \(s.pot) before the bet.")),
            Beat(t("콜한 뒤 전체 팟", "Whole pot after you call"), value: chips(s.pot + s.bet * (2 + s.callers)),
                 detail: s.callers == 0
                    ? t("팟 \(s.pot) + 상대 벳 \(s.bet) + 내 콜 \(s.bet).",
                        "Pot \(s.pot) + their bet \(s.bet) + your call \(s.bet).")
                    : t("팟 \(s.pot) + 상대 벳 \(s.bet) + 앞선 콜 \(s.bet * s.callers) + 내 콜 \(s.bet).",
                        "Pot \(s.pot) + bet \(s.bet) + call \(s.bet * s.callers) + your call \(s.bet).")),
            Beat(t("필요 에퀴티", "Required equity"), value: "\(pctText(s.requiredPct))%",
                 detail: t("내 콜 ÷ 전체 팟. 이기는 경우와 무승부 몫을 합친 에퀴티가 이보다 높으면 콜해요.",
                           "Your call ÷ the whole pot. Call if your equity, ties included, is higher.")),
        ]
    }

    public static func mdf(_ s: BetSpot, language: LearningLanguage = .korean) -> [Beat] {
        let t = language.text
        return [
            Beat(t("상대의 블러프", "Opponent's bluff"), value: t("\(s.bet)bb를 걸어요", "They risk \(s.bet)bb"),
                 detail: t("팟 \(s.pot)bb를 가져가려고 해요.", "They want the \(s.pot)bb pot.")),
            Beat(t("MDF · 최소 방어 빈도", "MDF · Minimum defense"), value: "\(pctText(s.mdfPct))%",
                 detail: t("팟 \(s.pot) ÷ (팟 \(s.pot) + 벳 \(s.bet)).", "Pot \(s.pot) ÷ (pot \(s.pot) + bet \(s.bet)).")),
            Beat(t("패를 충분히 남겨요", "Keep enough hands"),
                 detail: t("너무 자주 폴드하면 상대는 아무 패로나 벳해도 이익이에요. 한 패가 아니라 레인지 전체의 기준이에요.",
                           "Fold too often and they profit with any hand. This standard is for your whole range, not one hand.")),
        ]
    }

    // MARK: 에퀴티 감각

    public static func equitySense(_ s: EquitySenseSpot, language: LearningLanguage = .korean) -> [Beat] {
        let t = language.text
        let unseen = 52 - Set(s.hero + s.villain + s.board).count
        return [
            Beat(t("두 사람의 카드가 보여요", "Both hands are face up"),
                 detail: t("여기서 끝까지 갔을 때의 결과를 세어 봐요.", "Count how the hand can end from here."),
                 focus: .table),
            Beat(t("내 카드", "Your cards"), focus: .table, highlight: s.hero),
            Beat(t("상대 카드", "Opponent's cards"), focus: .table, highlight: s.villain),
            Beat(t("가능한 보드를 전부 세요", "Count every possible board"),
                 value: t("남은 \(unseen)장", "\(unseen) unseen cards"),
                 detail: t("이기는 경우에 무승부로 나눠 갖는 몫을 더해요. 그 비율이 에퀴티예요.",
                           "Add your wins and your share of tied pots. That is your equity."),
                 focus: .table),
            Beat(t("내 에퀴티", "Your equity"), value: "\(pctText(s.equityPct))%",
                 detail: t("어림이 아니라 전부 세어 본 정확한 값이에요.", "Exact, because every board was counted."),
                 focus: .table),
        ]
    }

    // MARK: EV 계산

    public static func evCall(_ s: EVCallSpot, language: LearningLanguage = .korean) -> [Beat] {
        let t = language.text
        let gain = s.pot + s.bet
        let (won, lost, sum) = addingUp(won: s.equityPct / 100 * Double(gain),
                                        lost: (1 - s.equityPct / 100) * Double(s.bet), sum: s.evBB)
        return [
            Beat(t("콜의 평균값을 구해요", "What a call is worth"),
                 detail: t("이길 때와 질 때를 확률만큼 반영해요.", "Weigh wins and losses by their chances.")),
            Beat(t("이길 때", "When you win"), value: "+\(gain)bb",
                 detail: t("\(pctText(s.equityPct))% 확률이라 평균 +\(decimalText(won))bb예요.",
                           "\(pctText(s.equityPct))% of the time: +\(decimalText(won))bb on average.")),
            Beat(t("질 때", "When you lose"), value: "−\(s.bet)bb",
                 detail: t("\(WholePercent.complementText(s.equityPct))% 확률이라 평균 −\(decimalText(lost))bb예요.",
                           "\(WholePercent.complementText(s.equityPct))% of the time: −\(decimalText(lost))bb on average.")),
            Beat(t("둘을 더하면", "Add the two"), value: "\(signedText(sum))bb",
                 detail: sum > 0 ? t("장기적으로 이득인 콜이에요.", "The call earns chips on average.")
                    : sum < 0 ? t("장기적으로 손해인 콜이에요.", "The call loses chips on average.")
                    : t("평균적으로 본전인 콜이에요.", "The call breaks even on average.")),
            Beat(t("이번 한 판의 결과는 상관없어요", "This hand's result doesn't matter"),
                 detail: t("한 판의 승패는 이 계산을 바꾸지 않아요.", "One win or loss doesn't change this math.")),
        ]
    }

    // MARK: 레인지 표기법

    public static func rangeNotation(_ s: RangeNotationSpot, language: LearningLanguage = .korean) -> [Beat] {
        let t = language.text
        let whole = BeatFocus.rangeGrid(s.range, highlight: nil)
        var beats = [
            Beat(t("여러 패를 줄여 쓴 표기예요", "Shorthand for a group of hands"), value: s.notation, focus: whole),
            Beat(t("모양마다 콤보 수가 달라요", "Each shape has its own count"),
                 detail: t("페어 6개, 같은 무늬 4개, 다른 무늬 12개예요.", "A pair has 6, same suit 4, different suits 12."),
                 focus: whole),
        ]
        for c in s.range.classes.prefix(6) {
            beats.append(Beat(c.description, value: t("\(c.comboCount)콤보", "\(c.comboCount) combos"),
                              detail: c.isPair ? t("페어", "Pair")
                                  : c.suited ? t("같은 무늬", "Same suit") : t("다른 무늬", "Different suits"),
                              focus: .rangeGrid(s.range, highlight: c)))
        }
        let rest = s.range.classes.count - 6
        if rest > 0 {
            beats.append(Beat(t("나머지 \(rest)개도 같은 방식이에요",
                                rest == 1 ? "The same for the last one" : "The same for the other \(rest)"), focus: whole))
        }
        beats.append(Beat(t("전부 더하면", "Add them all up"), value: t("\(s.comboCount)콤보", "\(s.comboCount) combos"),
                          detail: t("전체 1,326개 중 \(pctText(s.range.percent))%예요.",
                                    "That is \(pctText(s.range.percent))% of all 1,326 combos."),
                          focus: whole))
        return beats
    }

    // MARK: RFI 차트

    public static func rfi(_ s: RFISpot, language: LearningLanguage = .korean) -> [Beat] {
        let t = language.text
        let hand = s.handClass, seat = s.seat.rawValue
        let percent = Int(RFIChart.openPercent[s.seat] ?? 0)
        let points = pctTextScore(Chen.score(hand))
        let behind = s.seat.playersBehind(preflop: true)
        let answer: String
        if s.opens {
            answer = t("\(KO.topic(hand.description)) \(seat) 레인지 안에 있어요.", "\(hand.description) is inside the \(seat) range.")
        } else if let only = RFIChart.onlySeatOpening(s.hand)?.rawValue {
            answer = t("\(KO.topic(hand.description)) \(only)만 오픈해요. \(KO.topic(seat)) 폴드해요.",
                       "Only \(only) opens \(hand.description). \(seat) folds it.")
        } else if let earliest = RFIChart.earliestSeatOpening(s.hand)?.rawValue {
            answer = t("\(KO.topic(hand.description)) \(earliest)부터 오픈해요. \(seat)에선 일러요.",
                       "\(hand.description) opens from \(earliest). \(seat) is too early.")
        } else {
            answer = t("\(KO.topic(hand.description)) 어느 자리에서도 오픈하지 않아요.", "No seat opens \(hand.description) in this chart.")
        }
        let chart = BeatFocus.rangeGrid(RFIChart.range(for: s.seat), highlight: hand)
        return [
            Beat(t("내 패", "Your hand"), value: hand.description, focus: .table, highlight: s.hand),
            Beat(t("내 자리", "Your seat"), value: seat,
                 detail: s.seat == .sb
                    ? t("뒤에는 1명뿐이에요. 하지만 플랍부터는 먼저 행동해서 BTN보다 덜 오픈해요.",
                        "Only 1 player is behind, but you act first after the flop, so open less than BTN.")
                    : t("뒤에 \(behind)명이 남았어요. 뒤에 사람이 많을수록 더 좋은 패만 오픈해요.",
                        "\(behind) players are behind you. The more there are, the fewer hands you open."),
                 focus: .table, highlight: s.hand),
            Beat(t("이 패의 점수", "The hand's score"),
                 value: t("\(points)점", points == "1" ? "1 point" : "\(points) points"),
                 detail: DrillTerms.chen(hand, in: language), focus: .table, highlight: s.hand),
            Beat(t("\(KO.subject(seat)) 오픈하는 레인지", "What \(seat) opens"), value: t("상위 \(percent)%", "Top \(percent)%"),
                 detail: t("점수가 높은 순서로 위에서 \(percent)%까지예요.", "The \(percent)% of hands with the highest scores."),
                 focus: chart),
            Beat(t("차트의 답", "Chart answer"), value: s.opens ? t("오픈", "Open") : t("폴드", "Fold"),
                 detail: answer, focus: chart),
        ]
    }

    // MARK: 레인지 리드

    /// The read, taken apart in the order a player actually takes it apart: what he
    /// did, who he is, where he did it from, and only then the shape that falls out.
    ///
    /// The point of the beats is that the answer is *derived* in front of the user:
    /// VPIP and PFR are printed, the seat adjustment is printed, and the grid appears
    /// last. A range handed over as a finished picture teaches nothing about reading.
    public static func rangeRead(_ s: RangeReadSpot, language: LearningLanguage = .korean) -> [Beat] {
        let t = language.text
        let style = s.archetype, seat = s.seat.rawValue
        let truth = s.trueRange, width = pctText(truth.percent)
        let raising = { if case .opened = s.action { return true } else { return false } }()
        let vpip = Int(style.vpip), pfr = Int(style.pfr)
        // A call leaves the raises out, so its seat is compared with the average call.
        let average = raising ? style.pfr : style.passiveGap
        // The printed numbers decide the words, so equal ones are never "wider" or "narrower".
        let seatEffect = width == pctText(average)
            ? t("이고, 이 자리도 비슷해요.", ", about the same as here.")
            : truth.percent > average ? t("이라 여기서는 더 넓어져요.", ", so this range is wider.")
                                      : t("이라 여기서는 더 좁아져요.", ", so this range is narrower.")
        let actions = s.actionLines(in: language)

        var beats = [
            Beat(t("상대가 한 행동", "What they did"), value: raising ? t("오픈 레이즈", "Raised first") : t("콜", "Called"),
                 detail: t("보이는 건 행동뿐이에요. 카드는 안 보여요.", "You see the action, not their cards."),
                 focus: .actionList(actions, lit: raising ? 0 : 1)),
            Beat(t("상대의 평소 스타일", "Opponent's usual style"), value: style.beginnerTitle(in: language),
                 detail: style.beginnerDescription(in: language) + ".", focus: .actionList(actions, lit: nil)),
            Beat(t("숫자로 보면", "The numbers"), value: "VPIP \(vpip)% · PFR \(pfr)%",
                 detail: raising
                    ? t("레이즈하는 비율(PFR)은 \(pfr)%예요. 평균적으로 상위 \(pfr)%를 오픈해요.",
                        "PFR is \(pfr)%: on average they open the top \(pfr)% of hands.")
                    : t("전체 핸드 중 \(vpip)%에 참여하고, 전체 핸드 중 \(pfr)%에서 레이즈해요. 나머지 \(vpip - pfr)%는 콜이에요.",
                        "They play \(vpip)% of all hands and raise \(pfr)% of all hands. The other \(vpip - pfr)% are calls."),
                 focus: .actionList(actions, lit: nil)),
            Beat(t("자리를 반영하면", "Now account for the seat"),
                 value: raising ? t("상위 \(width)%", "Top \(width)%") : t("전체의 \(width)%", "\(width)% of hands"),
                 detail: t("\(KO.topic(seat)) 뒤에 \(s.seat.playersBehind(preflop: true))명이 남았어요. "
                           + "\(Int(average))%는 모든 자리의 평균\(seatEffect)",
                           "\(seat) has \(DrillTerms.count(s.seat.playersBehind(preflop: true), " players")) behind. "
                           + "\(Int(average))% is the all-seat average\(seatEffect)"),
                 focus: .actionList(actions, lit: nil)),
            Beat(t("그래서 이 모양", "That gives this shape"), value: t("\(truth.classes.count)가지 패", "\(truth.classes.count) hands"),
                 detail: raising
                    ? t("점수가 높은 순서로 위에서 \(width)%까지예요.", "The \(width)% of hands with the highest scores.")
                    : t("올릴 패를 뺀 나머지예요. 플레이할 만하지만 올리기엔 아쉬워요.",
                        "What is left after the raises: good enough to play, not to raise."),
                 focus: .rangeGrid(truth, highlight: nil)),
        ]
        // The shape is the second half of a read, so name whichever category this
        // range actually leans on rather than claiming a generic tilt.
        let deck = HandRange(HandClass.all)
        if !RangeTendency.allCases.contains(where: { truth.tendencyShare($0) > deck.tendencyShare($0) }) {
            beats.append(Beat(t("어디에 몰려 있나", "Where it leans"), value: t("고르게 퍼져 있어요", "Spread evenly"),
                              detail: t("어느 한 종류에 몰려 있지 않아요. 넓이만큼 모양도 중요해요.",
                                        "No kind of hand stands out. Shape matters as much as width."),
                              focus: .rangeGrid(truth, highlight: nil)))
        } else if let lean = RangeTendency.allCases.max(by: { truth.tendencyShare($0) < truth.tendencyShare($1) }) {
            let share = Int((truth.tendencyShare(lean) * 100).rounded())
            beats.append(Beat(t("어디에 몰려 있나", "Where it leans"), value: DrillTerms.tendency(lean, in: language),
                              detail: t("\(KO.subject(DrillTerms.tendency(lean, in: .korean))) 이 레인지의 \(share)%를 차지해요. 넓이만큼 모양도 중요해요.",
                                        "\(DrillTerms.tendency(lean, in: .english)) make up \(share)% of this range. Shape matters as much as width."),
                              focus: .rangeGrid(truth, highlight: nil)))
        }
        return beats
    }

    // MARK: 히트 프리퀀시

    /// Builds the number instead of stating it: the board, then the range, then what
    /// that range actually made on it, then the share that is a real pair.
    public static func hitFrequency(_ s: HitFrequencySpot, language: LearningLanguage = .korean) -> [Beat] {
        let t = language.text
        let made = s.distribution, seat = s.seat.rawValue
        let paired = pctText(made.pairOrBetter * 100)
        let missed = made.wholeShares[.air] ?? 0
        let bar = BeatFocus.buckets([BucketBar(label: t("\(seat) 오픈 레인지", "\(seat) opening range"), distribution: made)])
        return [
            Beat(t("공용 카드", "Shared cards"), value: DrillTerms.boardHeadline(s.texture, in: language),
                 detail: t("먼저 높은 카드, 무늬, 페어가 있는지 봐요.", "First check the high card, suits and pairs."),
                 focus: .table, highlight: s.board),
            Beat(t("상대 레인지", "Opponent's range"),
                 value: t("상위 \(pctText(RFIChart.openPercent[s.seat] ?? 0))%", "Top \(pctText(RFIChart.openPercent[s.seat] ?? 0))%"),
                 detail: t("\(KO.subject(seat)) 오픈하는 레인지예요.", "What \(seat) opens with."),
                 focus: .rangeGrid(s.range, highlight: nil)),
            Beat(t("보이는 카드를 뺀 뒤", "After visible cards"), value: t("\(made.liveCombos)콤보 남음", "\(made.liveCombos) combos left"),
                 detail: t("보드에 깔린 카드는 상대가 가질 수 없어요.", "They can't hold a card on the board."),
                 focus: .table, highlight: s.board),
            // The five numbers are already printed under the bar; repeating them here
            // would put the same list in both zones. The detail carries the reading.
            Beat(t("남은 콤보가 만든 것", "What those combos made"), value: t("페어 이상 \(paired)%", "Pair or better \(paired)%"),
                 detail: t("막대의 왼쪽 끝이 약한 쪽이에요. \(missed)%는 페어도 드로우도 없어요.",
                           "The left end of the bar is weak. \(missed)% have neither a pair nor a draw."),
                 focus: bar),
            Beat(t("그래서 답은", "So the answer is"), value: "\(paired)%",
                 detail: made.pairOrBetter * 100 < 49.5
                    ? t("절반 넘게 페어가 없어요. 그래서 페어 없이 벳해도 통할 때가 있어요.",
                        "More than half have no pair. That is why a bet can work without a pair.")
                    : t("적어도 절반은 페어가 있어요. 그래서 페어 없이 벳하면 콜을 받기 쉬워요.",
                        "At least half have a pair. A bet without a pair is called more often here."),
                 focus: bar),
        ]
    }

    // MARK: 레인지 어드밴티지

    /// Two distributions side by side, because the whole answer is the comparison.
    public static func rangeAdvantage(_ s: RangeAdvantageSpot, language: LearningLanguage = .korean) -> [Beat] {
        let t = language.text
        let o = rangeOnBoard(s.openerRange, board: s.board), c = rangeOnBoard(s.callerRange, board: s.board)
        let opener = s.openerSeat.rawValue, caller = s.callerSeat.rawValue
        let style = s.caller.beginnerTitle(in: language)
        let equity = s.openerEquityPct
        let gap = widestGap(opener: o, caller: c)
        let bars = BeatFocus.buckets([
            BucketBar(label: t("\(opener) 오픈 레인지", "\(opener) opening range"), distribution: o),
            BucketBar(label: t("\(caller) 콜 레인지", "\(caller) calling range"), distribution: c),
        ])
        return [
            Beat(t("공용 카드", "Shared cards"), value: DrillTerms.boardHeadline(s.texture, in: language),
                 detail: t("\(opener) 오픈, \(caller) 콜. 플랍은 누구 편일까요?", "\(opener) opens, \(caller) calls. Whose flop is it?"),
                 focus: .table, highlight: s.board),
            Beat(t("오프너의 레인지", "Opener's range"),
                 value: t("상위 \(pctText(s.openerRange.percent))%", "Top \(pctText(s.openerRange.percent))%"),
                 // Not "tight": a late seat opens wide. The strongest hands are in every one.
                 detail: t("오프너는 가장 강한 패를 모두 갖고 있어요.", "The opener has all of the strongest hands."),
                 focus: .rangeGrid(s.openerRange, highlight: nil)),
            Beat(t("콜러의 레인지", "Caller's range"),
                 value: t("전체의 \(pctText(s.callerRange.percent))%", "\(pctText(s.callerRange.percent))% of hands"),
                 detail: t("\(style) 상대가 이 오픈에 레이즈하지 않고 콜만 하는 패들이에요.",
                           "The hands this \(s.caller == .station ? "caller" : style.lowercased() + " player") just calls with, instead of re-raising."),
                 focus: .rangeGrid(s.callerRange, highlight: nil)),
            // The bucket that actually separates them, not a fixed one: on many
            // boards two-pair-plus is 2% against 0% and says nothing.
            Beat(t("차이가 가장 큰 패 · \(DrillTerms.madeHand(gap, in: language))",
                   "Biggest gap · \(DrillTerms.madeHandInSentence(gap, in: language))"),
                 value: t("오프너 \(pctText(o.share(gap) * 100))% · 콜러 \(pctText(c.share(gap) * 100))%",
                          "Opener \(pctText(o.share(gap) * 100))% · caller \(pctText(c.share(gap) * 100))%"),
                 detail: t("같은 보드인데 만든 패가 달라요. 이 차이가 레인지 어드밴티지예요.",
                           "Same board, different hands. That gap is range advantage."),
                 focus: bars),
            Beat(t("그래서 에퀴티는", "So the equity is"), value: t("오프너 \(pctText(equity))%", "Opener \(pctText(equity))%"),
                 detail: equity > 52 ? t("오프너가 앞서서 벳하기 좋은 보드예요.", "The opener leads. A good board to bet.")
                    : equity < 48 ? t("콜러가 앞서요. 오프너는 신중하게 벳해야 해요.", "The caller leads. The opener bets carefully.")
                    : t("거의 반반이에요.", "It is close to even."),
                 focus: bars),
        ]
    }

    // MARK: 액션 리드

    /// Rule → inversion → shape change. The policy table row is shown *as the rule*
    /// before the bars, because the whole claim of the drill is that the number is
    /// checkable against a published table rather than read off a black box.
    public static func actionRead(_ s: ActionReadSpot, language: LearningLanguage = .korean) -> [Beat] {
        let t = language.text
        let acted = s.acted, full = s.full
        let seat = s.villainSeat.rawValue, bets = s.action == .bet
        let size = pctText(s.policy.betFraction * 100)
        let before = pctText(full.pairOrBetter * 100), after = pctText(acted.distribution.pairOrBetter * 100)
        let bars = BeatFocus.buckets([
            BucketBar(label: t("행동 전", "Before the action"), distribution: full),
            BucketBar(label: t("행동 후", "After the action"), distribution: acted.distribution),
        ])
        // One line per bucket: what this archetype does with it when checked to.
        let rules = MadeHand.allCases.map {
            "\(DrillTerms.madeHand($0, in: language)) → \(s.policy.opens(with: $0) ? t("벳", "bet") : t("체크", "check"))"
        }
        return [
            Beat(t("상황", "What happened"),
                 value: bets ? t("플랍에서 \(size)% 벳", "Bets \(size)% on the flop") : t("플랍에서 체크", "Checks on the flop"),
                 detail: t("\(seat)에서 오픈한 \(s.villain.beginnerTitle(in: .korean)) 상대예요.\n\(DrillTerms.board(s.texture, in: .korean))",
                           "\(seat) opened. Style: \(s.villain.beginnerTitle(in: .english)).\n\(DrillTerms.board(s.texture, in: .english))"),
                 focus: .table, highlight: s.board),
            Beat(t("행동하기 전", "Before the action"), value: t("상위 \(pctText(s.range.percent))%", "Top \(pctText(s.range.percent))%"),
                 detail: t("\(seat)에서 오픈하는 레인지 그대로예요.", "Everything they open with from \(seat)."),
                 focus: .rangeGrid(s.range, highlight: nil)),
            Beat(t("이 상대의 플랍 규칙", "This opponent's flop rule"),
                 detail: t("패마다 행동이 정해져 있어요. 드로우는 한 장만 더 오면 스트레이트나 플러시가 되는 패예요.",
                           "Each kind of hand has a set action. A draw is one card away from a straight or a flush."),
                 focus: .actionList(rules, lit: nil)),
            Beat(t("남은 패", "Hands still possible"), value: t("\(acted.combos)콤보", DrillTerms.count(acted.combos, " combos")),
                 detail: s.leftBucketList(in: language, after: acted),
                 focus: bars),
            Beat(t("행동한 뒤 페어 이상", "Pair or better after the action"), value: "\(after)%",
                 detail: (before != after
                    ? t("행동하기 전에는 \(before)%였어요. 행동 하나로 남은 패가 달라져요.",
                        "It was \(before)% before. One action changes the hands that are left.")
                    : ActionShift(from: full, to: acted.distribution).verdict == .unchanged
                    ? t("행동하기 전에도 \(before)%였어요. 이번 행동으로는 거의 달라지지 않았어요.",
                        "It was \(before)% before, too. This action hardly changed anything.")
                    : t("행동하기 전에도 \(before)%였어요. 비율은 같아도 남은 패는 달라졌어요.",
                        "It was \(before)% before, too. The share is the same, but the hands changed."))
                    + (s.pairedBoardNote(in: language).map { "\n" + $0 } ?? ""),
                 focus: bars),
        ]
    }

    // MARK: 디펜드 차트

    /// Derives the chart instead of asserting it: the opener's range, the two shares
    /// applied to its width, then the finished bands with the hand ringed.
    public static func defend(_ s: DefendSpot, language: LearningLanguage = .korean) -> [Beat] {
        let t = language.text
        let seat = s.opener.rawValue, hand = s.handClass.description
        let width = RFIChart.openPercent[s.opener] ?? 0
        let cuts = DefendChart.cuts(vsOpenFrom: s.opener)
        let raise = exactPctText(cuts.raiseAgain), call = exactPctText(cuts.callTo)
        let chart = BeatFocus.defendChart(opener: s.opener, highlight: s.handClass)
        return [
            Beat(t("상대가 먼저 레이즈했어요", "Your opponent raises first"), value: t("\(seat) 3bb 오픈", "\(seat) opens to 3bb"),
                 detail: t("폴드, 콜, 다시 올리기(3벳) 중 골라요.", "Fold, call, or raise again (3-bet)."),
                 focus: .table),
            Beat(t("상대가 오픈하는 레인지", "Hands they open with"), value: t("상위 \(pctText(width))%", "Top \(pctText(width))%"),
                 detail: t("이 넓이에 맞춰 내 레인지도 달라져요.", "Your own range follows this width."),
                 focus: .rangeGrid(RFIChart.range(for: s.opener), highlight: nil)),
            Beat(t("패를 나누는 기준", "How the chart divides hands"),
                 detail: t("상대가 넓게 오픈할수록 더 많은 패로 맞서요.", "The wider they open, the more you play."),
                 focus: .actionList([
                     t("오픈 넓이 \(pctText(width))%", "They open \(pctText(width))%"),
                     t("상위 \(raise)% → 3벳", "Top \(raise)% → 3-bet"),
                     t("\(call)%까지 → 콜", "Up to \(call)% → call"),
                     t("나머지 → 폴드", "The rest → fold"),
                 ], lit: nil)),
            Beat(t("내 패 찾기", "Find your hand"), value: hand,
                 detail: t("빨강은 3벳, 주황은 콜이에요.", "Red is 3-bet, amber is call."), focus: chart),
            Beat(t("차트의 답", "Chart answer"), value: DrillTerms.action(s.correct, in: language),
                 detail: t("테이블의 프리플랍도 같은 차트로 봐요.", "The table uses this chart before the flop."), focus: chart),
        ]
    }

    // MARK: EV 손실

    /// Walks the price and the equity separately, then puts a **number on each option**
    /// before naming a winner. 콜/폴드 above ends at "which one" on purpose: that node
    /// teaches the comparison. This one has to end at "how much", because the whole
    /// point of the concept is that being wrong is not one thing.
    public static func evLoss(_ s: EVLossSpot, language: LearningLanguage = .korean) -> [Beat] {
        let t = language.text
        let ev = s.callEVbb, equity = pctText(s.equityPct)
        let range = BeatFocus.rangeGrid(s.villainRange, highlight: nil)
        return [
            Beat(t("리버까지 나왔어요", "The river is out"), value: t("팟 \(s.pot)bb · 벳 \(s.bet)bb", "Pot \(s.pot)bb · bet \(s.bet)bb"),
                 detail: t("카드가 다 나와서 패는 더 바뀌지 않아요.", "All cards are out, so no hand can change."),
                 focus: .table, highlight: s.hero),
            // The range is a premise, not a read: the app states it rather than
            // claiming to know it (spec §3.1).
            Beat(t("상대 레인지", "Opponent's range") + " · " + s.villain.beginnerTitle(in: language),
                 value: t("\(s.villainSeat.rawValue) 오픈", "\(s.villainSeat.rawValue) opens"),
                 detail: t("\(s.villainSeat.rawValue)에서 오픈하는 레인지 그대로예요. 뒤의 행동으로 좁히지 않아요.",
                           "Everything they open with, not narrowed by later actions."), focus: range),
            Beat(t("이 레인지 상대로 내 에퀴티", "Your equity against it"), value: "\(equity)%",
                 detail: t("한 패가 아니라 레인지 전체를 상대로 계산했어요.", "Against the whole range, not one hand."),
                 focus: range),
            Beat(t("필요 에퀴티", "Required equity"), value: "\(pctText(s.requiredPct))%",
                 detail: t("콜 \(s.bet) ÷ (팟 \(s.pot) + 벳 \(s.bet) + 콜 \(s.bet)).", "Call \(s.bet) ÷ (pot \(s.pot) + bet \(s.bet) + call \(s.bet))."),
                 focus: .table),
            Beat(t("콜의 EV", "EV of calling"), value: "\(signedText(ev))bb",
                 detail: t("\(equity)% 확률로 \(s.pot + s.bet)bb를 얻고, 나머지 \(WholePercent.complementText(s.equityPct))% 확률로 \(s.bet)bb를 잃어요.",
                           "You win \(s.pot + s.bet)bb \(equity)% of the time and lose \(s.bet)bb the other \(WholePercent.complementText(s.equityPct))%."),
                 focus: .table),
            // The concluding beat is the concept: two prices, and a gap between them.
            Beat(t("폴드는 언제나 0bb", "A fold is always 0bb"), value: t("차이 \(bbText(abs(ev)))bb", "Gap \(bbText(abs(ev)))bb"),
                 detail: abs(s.equityPct - s.requiredPct) < 3
                    ? t("두 값이 비슷해서 어느 쪽이든 차이가 작아요.", "Nearly equal, so the choice matters little.")
                    : t("틀린 쪽을 고르면 평균 이만큼을 잃어요.", "The wrong choice costs this on average."),
                 focus: .table),
        ]
    }

    // MARK: 콜/폴드

    public static func callFold(_ s: CallFoldSpot, language: LearningLanguage = .korean) -> [Beat] {
        let t = language.text
        let (share, needed) = WholePercent.comparedTexts(s.equityPct, s.requiredPct)
        return [
            Beat(t("결정의 가격", "Price of the decision"), value: t("팟 \(s.pot)bb · 벳 \(s.bet)bb", "Pot \(s.pot)bb · bet \(s.bet)bb"), focus: .table),
            Beat(t("내 몫의 비율", "Your share of the pot"), value: "\(share)%",
                 detail: t("이기는 경우와 무승부로 나누는 몫을 포함해요.", "Includes wins and your share of tied pots."),
                 focus: .table, highlight: s.hero),
            Beat(t("필요 에퀴티", "Required equity"), value: "\(needed)%"),
            Beat(t("두 값을 비교해요", "Compare the two"),
                 value: s.breaksEven ? t("어느 쪽이든 본전", "Either breaks even")
                    : s.correctIsCall ? t("콜", "Call") : t("폴드", "Fold"),
                 detail: t("내 몫 \(share)% · 필요 \(needed)%", "You have \(share)% · need \(needed)%")),
        ]
    }

    // MARK: helpers

    /// Ace first, down to the two; spades first within a rank.
    public static func byRank(_ a: Card, _ b: Card) -> Bool {
        a.rank == b.rank ? a.suit > b.suit : a.rank > b.rank
    }

    static func pctTextScore(_ x: Double) -> String {
        abs(x - x.rounded()) < 0.01 ? "\(Int(x.rounded()))" : String(format: "%.1f", x)
    }

    /// A win and a loss as they are printed, with one decimal, so that they add up to the printed
    /// sum. The sum keeps its own rounding, because it is the graded number; whichever part has to
    /// move less takes the difference.
    static func addingUp(won: Double, lost: Double, sum: Double) -> (won: Double, lost: Double, sum: Double) {
        func tenths(_ x: Double) -> Int { Int(((Double(String(format: "%.1f", x)) ?? x) * 10).rounded()) }
        var up = tenths(won), down = tenths(lost)
        let total = tenths(sum)
        if up - down != total {
            let fittingDown = up - total, fittingUp = down + total
            if abs(Double(fittingDown) / 10 - lost) <= abs(Double(fittingUp) / 10 - won) { down = fittingDown } else { up = fittingUp }
        }
        return (Double(up) / 10, Double(down) / 10, Double(total) / 10)
    }

    /// An amount in a sum, with its sign: "+12", "−2.5", "0".
    private static func signedText(_ x: Double) -> String {
        abs(x) < 0.05 ? "0" : (x < 0 ? "−" : "+") + decimalText(abs(x))
    }
}

/// Two hole cards in reading order, higher card first, wherever a hand is drawn or named: a
/// question, its worked example and its result show them in the same places. Spots, lessons and
/// the table state keep the dealt order, which saved picks count on.
extension Array where Element == Card {
    public var highCardFirst: [Card] { sorted(by: BeatScript.byRank) }
}

extension Array where Element == String {
    /// The same order for the table state's card names.
    public var highCardFirst: [String] {
        sorted { a, b in
            guard let x = Card(a), let y = Card(b) else { return false }
            return BeatScript.byRank(x, y)
        }
    }
}
