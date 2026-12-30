// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import Foundation
@testable import GlassTableDrills
import GlassTableEngine
import XCTest

/// Worked examples and reasons print generated numbers and then say something about them. These
/// tests deal many spots, the rare ones included, and read the words against the numbers beside
/// them, so a general remark can never contradict the deal it stands under.
final class WorkedExampleTruthTests: XCTestCase {
    /// Deals that few seeds produce. Outs: no card of the suit wins, or all four of it are shared.
    static let noWinningSuitCard: [(DrillLevel, UInt64)] = [(.learn, 228), (.learn, 287), (.learn, 1397), (.learn, 1811), (.learn, 3150)]
    static let fourOnTheBoard: [(DrillLevel, UInt64)] = [(.learn, 639), (.learn, 1060), (.apply, 69), (.sharp, 492)]
    /// Call or fold: exactly even, and two shares that only differ after the decimal point.
    static let exactlyEven: [(DrillLevel, UInt64)] = [(.learn, 82), (.learn, 1306), (.apply, 477), (.sharp, 269), (.sharp, 767)]
    static let nearlyEven: [(DrillLevel, UInt64)] = [(.learn, 118), (.learn, 235), (.sharp, 292)]

    private let both: [LearningLanguage] = [.korean, .english]
    private func words(_ beat: Beat) -> String { [beat.caption, beat.value, beat.detail].compactMap { $0 }.joined(separator: "\n") }
    private func words(_ beats: [Beat]) -> String { beats.map(words).joined(separator: "\n") }
    /// Every number in a text, with its sign, a real minus included.
    private func numbers(_ text: String) -> [Double] {
        let pattern = try! NSRegularExpression(pattern: "[+−]?[0-9]+(\\.[0-9]+)?")
        return pattern.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap {
            Double(text[Range($0.range, in: text)!].replacingOccurrences(of: "−", with: "-").replacingOccurrences(of: "+", with: ""))
        }
    }

    // Seats

    func testTheOpeningRuleIsOnlyTaughtBeforeTheFlop() {
        for seat in Position.allCases {
            for preflop in [true, false] {
                let spot = PositionSpot(question: .behind(seat, preflop: preflop))
                let ko = words(BeatScript.position(spot)), en = words(BeatScript.position(spot, language: .english))
                XCTAssertEqual(ko.contains("패를 줄여요"), preflop, ko)
                XCTAssertEqual(en.contains("fewer hands"), preflop, en)
            }
        }
    }

    // Pots and prices

    func testTheChipsNamedInAPotAddUpToThePrintedPot() throws {
        for pot in BetSpotGenerator.pots {
            for callers in 0...1 {
                let spot = BetSpot(pot: pot, bet: pot / 2, callers: callers)
                for language in both {
                    let beat = BeatScript.potOdds(spot, language: language)[1]
                    let parts = numbers(try XCTUnwrap(beat.detail)), whole = numbers(try XCTUnwrap(beat.value))
                    XCTAssertEqual(parts.count, 3 + callers, words(beat))
                    XCTAssertEqual(parts.reduce(0, +), try XCTUnwrap(whole.first), words(beat))
                }
            }
        }
    }

    func testThePartsOfACallAddUpToItsPrintedValue() throws {
        var even = 0
        for level in DrillLevel.allCases {
            for seed in 1...1200 as ClosedRange<UInt64> {
                let spot = EVCallSpotGenerator.spot(baseSeed: seed, index: 0, level: level)
                for language in both {
                    let beats = BeatScript.evCall(spot, language: language)
                    let won = try XCTUnwrap(numbers(try XCTUnwrap(beats[1].detail)).last)
                    let lost = try XCTUnwrap(numbers(try XCTUnwrap(beats[2].detail)).last)
                    let sum = try XCTUnwrap(numbers(try XCTUnwrap(beats[3].value)).first)
                    XCTAssertEqual(won + lost, sum, accuracy: 1e-6, words(beats))
                    // Rounding moves no part by more than one step of what is printed.
                    XCTAssertEqual(won, spot.equityPct / 100 * Double(spot.pot + spot.bet), accuracy: 0.1 + 1e-9, words(beats))
                    XCTAssertEqual(-lost, (1 - spot.equityPct / 100) * Double(spot.bet), accuracy: 0.1 + 1e-9, words(beats))
                    XCTAssertEqual(sum, spot.evBB, accuracy: 0.05 + 1e-9, words(beats))
                    let verdict = try XCTUnwrap(beats[3].detail)
                    XCTAssertEqual(verdict.contains(language.text("이득", "earns")), sum > 0, words(beats))
                    XCTAssertEqual(verdict.contains(language.text("손해", "loses")), sum < 0, words(beats))
                    if sum == 0 { even += 1 }
                }
            }
        }
        XCTAssertGreaterThan(even, 0, "A call that prints 0 has to be among the deals")
    }

    func testBothAnswersAreRightWhenACallBreaksExactlyEven() throws {
        for (level, seed) in Self.exactlyEven {
            let spot = CallFoldSpotGenerator.spot(baseSeed: seed, index: 0, level: level)
            XCTAssertTrue(spot.breaksEven, "\(level) \(seed)")
            for language in both {
                for calls in [true, false] {
                    let reveal = gradeCallFold(userCalls: calls, spot: spot, language: language)
                    XCTAssertEqual(reveal.band, .spotOn)
                    XCTAssertTrue(reveal.whyText.contains(language.text("어느 쪽을 골라도 맞아요", "either choice is right")), reveal.whyText)
                    let shown = try XCTUnwrap(ConceptReveal(concept: .callFold, seed: seed, index: 0, level: level,
                                                            input: .boolean(calls), language: language))
                    XCTAssertEqual(shown.mine, shown.correct, "The answer given is shown as the right one")
                }
                let example = words(BeatScript.callFold(spot, language: language))
                XCTAssertTrue(example.contains(language.text("어느 쪽이든 본전", "Either breaks even")), example)
            }
        }
        for seed in 1...300 as ClosedRange<UInt64> {
            let spot = CallFoldSpotGenerator.spot(baseSeed: seed, index: 0)
            guard !spot.breaksEven else { continue }
            XCTAssertEqual([true, false].filter { gradeCallFold(userCalls: $0, spot: spot).band == .spotOn }, [spot.correctIsCall])
        }
    }

    func testTwoSharesThatDifferNeverPrintAsTheSameNumber() throws {
        let deals = Self.nearlyEven + (1...300).map { (.sharp, $0) }
        for (level, seed) in deals {
            let spot = CallFoldSpotGenerator.spot(baseSeed: seed, index: 0, level: level)
            guard !spot.breaksEven else { continue }
            let (mine, needed) = WholePercent.comparedTexts(spot.equityPct, spot.requiredPct)
            XCTAssertNotEqual(mine, needed)
            for language in both {
                let example = words(BeatScript.callFold(spot, language: language))
                XCTAssertTrue(example.contains("\(mine)%") && example.contains("\(needed)%"), example)
            }
        }
    }

    // Outs

    func testAFlushIsOnlyPromisedWhenACardOfItsSuitWins() {
        let deals = Self.noWinningSuitCard + Self.fourOnTheBoard + (1...250).map { (.learn, $0) }
        for (level, seed) in deals {
            let spot = OutsSpotGenerator.spot(baseSeed: seed, index: 0, level: level)
            guard let suit = spot.excluded.first?.suit else { continue }
            let suitWins = spot.outs.contains { $0.suit == suit }
            let shared = spot.board.filter { $0.suit == suit }.count == 4
            let ko = words(BeatScript.outs(spot)), en = words(BeatScript.outs(spot, language: .english))
            XCTAssertEqual(ko.contains("플러시로는 이길 수 없어요"), !suitWins, "\(level) \(seed)\n\(ko)")
            XCTAssertEqual(en.contains("A flush cannot win"), !suitWins, "\(level) \(seed)\n\(en)")
            if !suitWins {
                XCTAssertFalse(en.contains("not your only way"), en)
                XCTAssertFalse(ko.contains("플러시 말고도"), ko)
            }
            if shared {
                XCTAssertTrue(en.contains("The board has 4 "), en)
                XCTAssertFalse(en.contains("You have 4 "), en)
            }
        }
    }

    // Opening charts

    func testAHandIsOnlyCalledTooEarlyWhereALaterSeatOpensIt() throws {
        for hand in HandClass.all {
            let cards = try RFISpot.cards(of: hand)
            let openers = RFIChart.seats.filter { RFIChart.opens(cards, from: $0) }
            for seat in RFIChart.seats {
                let spot = RFISpot(hand: cards, seat: seat)
                for language in both {
                    let example = words(BeatScript.rfi(spot, language: language))
                    let reason = gradeRFI(userOpens: true, spot: spot, language: language).whyText
                    let firstSeat = gradeRFIFirstSeat(answer: 0, spot: spot, language: language).whyText
                    if seat == .sb {
                        XCTAssertFalse(example.contains(language.text("일러요", "too early")), example)
                    }
                    for text in [example, reason, firstSeat] {
                        for later in RFIChart.seats
                        where text.contains(language.text("\(later.rawValue)부터 오픈해요", "opens from \(later.rawValue).")) {
                            let from = try XCTUnwrap(RFIChart.seats.firstIndex(of: later))
                            XCTAssertEqual(openers, Array(RFIChart.seats[from...]), text)
                        }
                        for only in RFIChart.seats
                        where text.contains(language.text("\(only.rawValue)만 오픈해요", "Only \(only.rawValue) opens")) {
                            XCTAssertEqual(openers, [only], text)
                        }
                    }
                }
            }
        }
    }

    // Ranges

    func testARangeOnlyLeansTowardWhatItHoldsMoreOfThanTheDeck() throws {
        let deck = HandRange(HandClass.all)
        var evenly = 0
        for style in Archetype.allCases {
            for (place, seat) in RFIChart.seats.enumerated() {
                for calling in [false, true] where !(calling && place == 0) {
                    let spot = RangeReadSpot(archetype: style, action: calling ? .called(seat: seat, opener: RFIChart.seats[0]) : .opened(seat),
                                             archetypeShown: true)
                    let truth = spot.trueRange
                    let above = RangeTendency.allCases.filter { truth.tendencyShare($0) > deck.tendencyShare($0) }
                    for language in both {
                        let lean = try XCTUnwrap(BeatScript.rangeRead(spot, language: language)
                            .first { $0.caption == language.text("어디에 몰려 있나", "Where it leans") })
                        if above.isEmpty {
                            XCTAssertEqual(lean.value, language.text("고르게 퍼져 있어요", "Spread evenly"), words(lean)); evenly += 1
                        } else {
                            XCTAssertTrue(above.contains { DrillTerms.tendency($0, in: language) == lean.value }, words(lean))
                        }
                    }
                }
            }
        }
        XCTAssertGreaterThan(evenly, 0, "A range that leans on nothing has to be among them")
    }

    func testTheHitRemarkFollowsThePrintedShare() throws {
        var remarks: Set<String> = []
        for seed in 1...60 as ClosedRange<UInt64> {
            let spot = HitFrequencySpotGenerator.spot(baseSeed: seed, index: 0)
            let beats = BeatScript.hitFrequency(spot, language: .english)
            let share = try XCTUnwrap(beats.compactMap(\.value).flatMap(numbers).last)
            let remark = try XCTUnwrap(beats.compactMap(\.detail).first { $0.contains("have no pair") || $0.contains("have a pair") }, words(beats))
            XCTAssertEqual(remark.hasPrefix("More than half"), share < 50, "\(share)% \(remark)")
            XCTAssertEqual(remark.hasPrefix("At least half"), share >= 50, "\(share)% \(remark)")
            remarks.insert(String(remark.prefix(9)))
        }
        XCTAssertEqual(remarks.count, 2)
    }

    func testTheKindsNamedAfterAnActionAreTheOnesStillPossible() throws {
        var empty = 0, paired = 0, everythingBet = 0
        for seed in 1...250 as ClosedRange<UInt64> {
            let spot = ActionReadSpotGenerator.spot(baseSeed: seed, index: 0)
            let acted = spot.acted, full = spot.full
            func strong(_ d: RangeOnBoard) -> Double { (d.share(.topPair) + d.share(.strong)) * 100 }
            let still = abs(acted.distribution.pairOrBetter - full.pairOrBetter) * 100 <= 1
                && abs(strong(acted.distribution) - strong(full)) <= 1
            let left = MadeHand.allCases.filter { acted.distribution.share($0) > 0 }
            if left.count < MadeHand.allCases.filter({ spot.policy.buckets(after: spot.action).contains($0) }).count { empty += 1 }
            if spot.texture.isPaired { paired += 1 }
            let everyKind = left.count == MadeHand.allCases.count
            if spot.actsWithEverything, !everyKind { everythingBet += 1 }
            for language in both {
                let beats = BeatScript.actionRead(spot, language: language)
                let reason = gradeActionRead(estimate: Estimate(point: 50, lo: 40, hi: 60), spot: spot, language: language).whyText
                let named = everyKind ? language.text("모든 종류의 패", "every kind of hand")
                    : left.map { DrillTerms.madeHandInSentence($0, in: language) }.joined(separator: ", ")
                XCTAssertTrue(reason.hasSuffix(everyKind ? language.text("모든 종류의 패가 남아요.", "Every kind of hand is still possible.")
                                               : "\n" + named), reason)
                XCTAssertEqual(beats[3].detail?.lowercased(), named.lowercased(), words(beats[3]))
                let note = language.text("보드에 깔린 페어는 세지 않아요.", "The board's own pair doesn't count.")
                XCTAssertEqual(reason.contains(note), spot.texture.isPaired, reason)
                XCTAssertEqual(words(beats[4]).contains(note), spot.texture.isPaired, words(beats[4]))
                if words(beats[4]).contains(language.text("거의 달라지지 않았어요", "hardly changed")) {
                    XCTAssertTrue(still, words(beats[4]))
                }
            }
        }
        XCTAssertGreaterThan(empty, 10)
        XCTAssertGreaterThan(paired, 10)
        XCTAssertGreaterThan(everythingBet, 2, "a style that bets everything still has no one-pair hand on a paired board")
    }

    // The answer to a raise

    /// "Raise again in the top 7%; call up to 15%. T9s …": the hand's own number has to lie in the
    /// band the sentence puts it in, or the sentence says that it only just misses the better one.
    func testAHandNeverPrintsANumberInsideABandItMisses() throws {
        var missed = 0
        for seat in RFIChart.seats {
            let cuts = DefendChart.cuts(vsOpenFrom: seat)
            for hand in HandClass.all {
                let en = DefendChart.reason(for: hand, vsOpenFrom: seat, language: .english)
                let ko = DefendChart.reason(for: hand, vsOpenFrom: seat, language: .korean)
                let last = try XCTUnwrap(en.components(separatedBy: ". ").last)
                let rank = try XCTUnwrap(numbers(last.replacingOccurrences(of: hand.description, with: "")).first)
                let again = try XCTUnwrap(Double(exactPctText(cuts.raiseAgain))), call = try XCTUnwrap(Double(exactPctText(cuts.callTo)))
                XCTAssertTrue(en.contains("top \(exactPctText(cuts.raiseAgain))%; call up to \(exactPctText(cuts.callTo))%"), en)
                let misses = last.contains("just misses")
                XCTAssertEqual(ko.contains("바로 밖이라"), misses, ko)
                switch DefendChart.action(for: hand, vsOpenFrom: seat) {
                case .threeBet: XCTAssertTrue(rank <= again && !misses, en)
                case .call: XCTAssertTrue(misses ? rank == again : rank > again && rank <= call, en)
                case .fold: XCTAssertTrue(misses ? rank == call : rank > call, en)
                }
                if misses { missed += 1 }
            }
        }
        XCTAssertGreaterThan(missed, 0)
    }

    func testTheDefendExampleUsesTheChartsOwnEdges() throws {
        for seat in RFIChart.seats {
            let cuts = DefendChart.cuts(vsOpenFrom: seat)
            let spot = try XCTUnwrap((1...400 as ClosedRange<UInt64>).lazy
                .map { DefendSpotGenerator.spot(baseSeed: $0, index: 0) }.first { $0.opener == seat })
            for language in both {
                guard case let .actionList(lines, _) = BeatScript.defend(spot, language: language)[2].focus else {
                    return XCTFail("The third step lists the chart's bands")
                }
                XCTAssertEqual(lines.flatMap(numbers).dropFirst().filter { $0 != 3 }.map { "\(Int($0))" },
                               [exactPctText(cuts.raiseAgain), exactPctText(cuts.callTo)], "\(lines)")
            }
        }
    }
}
