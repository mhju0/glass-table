// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import Foundation
@testable import GlassTableDrills
import GlassTableEngine
import XCTest

/// The texts of the 18 skills in skill practice: the introduction, every step of the worked
/// example and the reason after an answer. Their numbers and cards are generated, so the check
/// samples a few deals of each skill; `GT_PARITY_SEEDS=30` samples more.
final class SkillPracticeLineParityTests: XCTestCase {
    private typealias Slot = LineParity.Slot

    func testSkillPracticeTextWrapsToTheSameNumberOfLinesInBothLanguages() throws {
        var parity = try LineParity()
        let seeds = ProcessInfo.processInfo.environment["GT_PARITY_SEEDS"].flatMap(UInt64.init) ?? 3
        for concept in Concept.allCases { introduction(concept, in: &parity) }
        try openingResults(in: &parity)
        try rareDeals(in: &parity)
        for seed in 1...seeds {
            let korean = LearningLanguageTests.walkthroughs(seed: seed, language: .korean)
            let english = LearningLanguageTests.walkthroughs(seed: seed, language: .english)
            for concept in Concept.allCases {
                let ko = try XCTUnwrap(korean[concept]), en = try XCTUnwrap(english[concept])
                XCTAssertEqual(ko.count, en.count, "\(concept) seed \(seed)")
                for (step, beats) in zip(ko, en).enumerated() {
                    workedStep("\(concept) \(seed).\(step)", beats, plain: concept == .potMath, in: &parity)
                }
                reasons(concept, seed: seed, in: &parity)
            }
        }
        XCTAssertGreaterThan(parity.blocks.count, 500)
        try parity.check("skills", wide: 3)
    }

    /// The graded table's answer to a raise: the raiser's rule and where this hand stands in it.
    /// The action panel leaves 319 pt for it on a 375 pt iPhone.
    func testTheDefendChartReasonWrapsToTheSameNumberOfLinesInBothLanguages() throws {
        var parity = try LineParity()
        let panel = Slot(name: "table reason", face: .regular, size: 16, width: 319)
        for seat in RFIChart.seats {
            for hand in HandClass.all {
                parity.add("\(hand) \(seat)", panel) { DefendChart.reason(for: hand, vsOpenFrom: seat, language: $0) }
            }
        }
        try parity.check("defend-reasons", wide: 0)
    }

    /// Answer buttons that share a row keep each text on one line in both languages, also on the
    /// narrowest sheet: iOS 26 leaves 319 pt for them on a 375 pt iPhone. `GTChoiceButton` draws a
    /// title at 17 pt, bold once answered, and the words under it at 14 pt.
    func testTheTextsOfAnswerButtonsThatShareARowFitOnOneLine() throws {
        let parity = try LineParity()
        let half: CGFloat = (319 - 10) / 2, third: CGFloat = (319 - 2 * 10) / 3
        func assertFits(_ text: String, _ face: LineParity.Face, _ size: CGFloat, in room: CGFloat, line: UInt = #line) {
            XCTAssertLessThanOrEqual(parity.width(text, face, size), room, text, line: line)
        }
        for language in LearningLanguage.allCases {
            for seat in Position.allCases {
                assertFits("A · \(seat.rawValue)", .semibold, 17, in: half)
                assertFits(seat.seatName(in: language).replacingOccurrences(of: "\n", with: " "), .regular, 14, in: half)
            }
            for answer in RFIFirstSeat.answers.indices {
                assertFits(RFIFirstSeat.label(answer, in: language), .semibold, 17, in: half)
            }
            for action in DefendAction.allCases {
                assertFits(DrillTerms.action(action, in: language), .semibold, 17, in: third)
            }
            assertFits(language.text("다시 올리기", "Raise again"), .regular, 14, in: third)
            for seed in 1...200 as ClosedRange<UInt64> {
                let combos = RangeNotationSpotGenerator.spot(baseSeed: seed, index: 0).comboCount
                for choice in BeginnerQuestionChoices.integers(answer: combos, bounds: 0...1326, seed: seed) {
                    // Four points of air on each side.
                    assertFits(DrillTerms.count(choice, language.text("콤보", " combos")), .semibold, 17, in: third - 8)
                }
                for choice in PotMathSpotGenerator.spot(baseSeed: seed, index: 0).answerChoices {
                    assertFits(DrillTerms.count(choice, language.text("칩", " chips")), .bold, 17, in: third)
                }
            }
        }
    }

    private func introduction(_ concept: Concept, in parity: inout LineParity) {
        let copy = { ConceptIntroduction.make(concept, language: $0) }
        parity.add("\(concept)", Slot(name: "introduction title", face: .bold, size: 26, width: Slot.sheet)) { copy($0).title }
        let card = Slot(name: "introduction", face: .regular, size: 16, width: Slot.sheetCard)
        parity.add("\(concept)", card) { copy($0).why }
        parity.add("\(concept)", card) { copy($0).how }
        parity.add("\(concept)", Slot(name: "purpose", face: .regular, size: 15, width: Slot.card)) { copy($0).why }
    }

    /// Deals the sampled seeds hardly ever produce, and texts that hang on a seat or a style: each
    /// has a sentence of its own.
    private func rareDeals(in parity: inout LineParity) throws {
        func example(_ id: String, _ beats: (LearningLanguage) -> [Beat]) {
            for (step, pair) in zip(beats(.korean), beats(.english)).enumerated() {
                workedStep("\(id).\(step)", (ko: pair.0, en: pair.1), plain: false, in: &parity)
            }
        }
        for seat in Position.allCases {
            for preflop in [true, false] {
                let spot = PositionSpot(question: .behind(seat, preflop: preflop))
                example("position \(seat) \(preflop)") { BeatScript.position(spot, language: $0) }
            }
        }
        for pot in BetSpotGenerator.pots {
            for fraction in BetSpotGenerator.fractions {
                let spot = BetSpot(pot: pot, bet: max(1, Int((fraction * Double(pot)).rounded())), callers: 1)
                example("pot odds \(spot.pot) \(spot.bet)") { BeatScript.potOdds(spot, language: $0) }
            }
        }
        for (level, seed) in WorkedExampleTruthTests.exactlyEven + WorkedExampleTruthTests.nearlyEven {
            let spot = CallFoldSpotGenerator.spot(baseSeed: seed, index: 0, level: level)
            example("call or fold \(level) \(seed)") { BeatScript.callFold(spot, language: $0) }
            for calls in [true, false] {
                reason("call or fold \(level) \(seed)", in: &parity) { gradeCallFold(userCalls: calls, spot: spot, language: $0).whyText }
            }
        }
        for (level, seed) in WorkedExampleTruthTests.noWinningSuitCard + WorkedExampleTruthTests.fourOnTheBoard {
            let spot = OutsSpotGenerator.spot(baseSeed: seed, index: 0, level: level)
            example("outs \(level) \(seed)") { BeatScript.outs(spot, language: $0) }
        }
        for hand in HandClass.all {
            let cards = try RFISpot.cards(of: hand)
            for seat in RFIChart.seats {
                let spot = RFISpot(hand: cards, seat: seat)
                example("rfi \(hand) \(seat)") { BeatScript.rfi(spot, language: $0) }
                reason("rfi \(hand) \(seat)", in: &parity) { gradeRFI(userOpens: true, spot: spot, language: $0).whyText }
            }
            let opening = RFISpot(hand: cards, seat: RFIChart.earliestSeatOpening(cards) ?? .btn)
            reason("first seat \(hand)", in: &parity) { gradeRFIFirstSeat(answer: 0, spot: opening, language: $0).whyText }
        }
        for style in Archetype.allCases {
            for seat in RFIChart.seats {
                let opened = RangeReadSpot(archetype: style, action: .opened(seat), archetypeShown: true)
                example("range \(style) \(seat)") { BeatScript.rangeRead(opened, language: $0) }
                guard seat != RFIChart.seats[0] else { continue }
                let called = RangeReadSpot(archetype: style, action: .called(seat: seat, opener: RFIChart.seats[0]), archetypeShown: true)
                example("range \(style) \(seat) calls") { BeatScript.rangeRead(called, language: $0) }
            }
        }
        for seat in RFIChart.seats {
            for hand in HandClass.all where hand.description.hasPrefix("A") || hand.description.hasPrefix("7") {
                let spot = DefendSpot(hand: try RFISpot.cards(of: hand), opener: seat)
                reason("defend \(hand) \(seat)", in: &parity) { gradeDefend(chosen: .call, spot: spot, language: $0).whyText }
            }
        }
        let deals = ProcessInfo.processInfo.environment["GT_PARITY_SEEDS"].flatMap(UInt64.init) ?? 3
        // 93 and 162: a style that bets everything, on a paired board.
        for seed in Array(1...(deals * 20)) + [93, 162] {
            let spot = ActionReadSpotGenerator.spot(baseSeed: seed, index: 0)
            example("action read \(seed)") { BeatScript.actionRead(spot, language: $0) }
            reason("action read \(seed)", in: &parity) {
                gradeActionRead(estimate: Estimate(point: 40, lo: 30, hi: 50), spot: spot, language: $0).whyText
            }
        }
    }

    /// The line that stands above the chart once an opening question is answered.
    private func openingResults(in parity: inout LineParity) throws {
        for hand in HandClass.all {
            for seat in RFIChart.seats {
                let spot = RFISpot(hand: try RFISpot.cards(of: hand), seat: seat)
                // A colour dot stands before the title.
                parity.add("rfi \(hand) \(seat.rawValue)", Slot(name: "opening title", face: .semibold, size: 15, width: Slot.page - 18)) {
                    spot.openingWords(in: $0).title
                }
                parity.add("rfi \(hand) \(seat.rawValue)", Slot(name: "opening detail", face: .regular, size: 13, width: Slot.page)) {
                    spot.openingWords(in: $0).detail
                }
            }
        }
    }

    /// A step without a picture stands large on the page; the others sit in the card under it.
    /// Pot math has a card for each action.
    private func workedStep(_ id: String, _ beats: (ko: Beat, en: Beat), plain: Bool, in parity: inout LineParity) {
        let beat = { (language: LearningLanguage) in language == .korean ? beats.ko : beats.en }
        if plain {
            parity.add(id, Slot(name: "pot caption", face: .semibold, size: 15, width: Slot.card)) { beat($0).caption }
            parity.add(id, Slot(name: "pot value", face: .bold, size: 22, width: Slot.card)) { beat($0).value }
            parity.add(id, Slot(name: "pot detail", face: .regular, size: 15, width: Slot.card)) { beat($0).detail }
            return
        }
        var onPage = false
        if case .none = beats.ko.focus { onPage = true }
        let large = Slot(name: "large", face: .bold, size: 34, width: Slot.page)
        let caption = beats.ko.value == nil
            ? onPage ? large : Slot(name: "heading", face: .bold, size: 22, width: Slot.card)
            : Slot(name: "caption", face: .semibold, size: onPage ? 15 : 13, width: Slot.card)
        parity.add(id, caption) { beat($0).caption }
        parity.add(id, onPage ? large : Slot(name: "value", face: .bold, size: 26, width: Slot.card)) { beat($0).value }
        parity.add(id, Slot(name: "detail", face: .regular, size: 16, width: Slot.card)) { beat($0).detail }
    }

    /// A sheet on iOS 26 and later is 16 pt narrower than on iOS 17 and 18.
    private func reason(_ id: String, in parity: inout LineParity, _ why: (LearningLanguage) -> String?) {
        for slot in [Slot(name: "reason", face: .regular, size: 16, width: Slot.sheetCard),
                     Slot(name: "reason, iOS 26", face: .regular, size: 16, width: Slot.sheetCard - 16)] {
            parity.add(id, slot, why)
        }
    }

    private func reasons(_ concept: Concept, seed: UInt64, in parity: inout LineParity) {
        for level in DrillLevel.allCases {
            for answer in answers(concept) {
                reason("\(concept) \(seed) \(level)", in: &parity) {
                    ConceptReveal(concept: concept, seed: seed, index: 0, level: level, input: answer,
                                  openerEquityPct: concept == .rangeAdvantage ? 54.2 : nil, language: $0)?.why
                }
            }
        }
    }

    private func answers(_ concept: Concept) -> [SavedDrillInput] {
        switch concept {
        case .showdown: [.integer(0), .integer(1), .integer(2)]
        case .potMath, .outs, .combos, .rangeNotation: [.integer(6)]
        case .position: [.integer(0), .integer(1)]
        case .potOdds, .mdf: [.integer(20), .integer(50)]
        case .callFold, .evLoss: [.boolean(true), .boolean(false)]
        case .rfi: [.boolean(true), .boolean(false), .integer(2)]
        case .rangeRead: [.range(width: 20, tendencies: [])]
        case .defend: [.action("fold"), .action("call"), .action("threeBet")]
        case .equitySense, .evCall, .hitFrequency, .actionRead, .rangeAdvantage: [.interval(point: 40, lo: 30, hi: 50)]
        }
    }
}
