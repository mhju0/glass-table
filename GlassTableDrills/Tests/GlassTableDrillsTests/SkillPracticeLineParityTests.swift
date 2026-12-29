// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import Foundation
@testable import GlassTableDrills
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

    private func introduction(_ concept: Concept, in parity: inout LineParity) {
        let copy = { ConceptIntroduction.make(concept, language: $0) }
        parity.add("\(concept)", Slot(name: "introduction title", face: .bold, size: 26, width: Slot.sheet)) { copy($0).title }
        let card = Slot(name: "introduction", face: .regular, size: 16, width: Slot.sheetCard)
        parity.add("\(concept)", card) { copy($0).why }
        parity.add("\(concept)", card) { copy($0).how }
        parity.add("\(concept)", Slot(name: "purpose", face: .regular, size: 15, width: Slot.page - 2 * 18)) { copy($0).why }
    }

    /// A step without a picture stands large on the page; the others sit in the card under it.
    /// Pot math has a page of its own.
    private func workedStep(_ id: String, _ beats: (ko: Beat, en: Beat), plain: Bool, in parity: inout LineParity) {
        let beat = { (language: LearningLanguage) in language == .korean ? beats.ko : beats.en }
        if plain {
            let page = Slot.page - 2 * 14
            parity.add(id, Slot(name: "pot caption", face: .semibold, size: 15, width: page)) { beat($0).caption }
            parity.add(id, Slot(name: "pot value", face: .bold, size: 22, width: page)) { beat($0).value }
            parity.add(id, Slot(name: "pot detail", face: .regular, size: 15, width: page)) { beat($0).detail }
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

    private func reasons(_ concept: Concept, seed: UInt64, in parity: inout LineParity) {
        // A sheet on iOS 26 and later is 16 pt narrower than on iOS 17 and 18.
        let slots = [Slot(name: "reason", face: .regular, size: 16, width: Slot.sheetCard),
                     Slot(name: "reason, iOS 26", face: .regular, size: 16, width: Slot.sheetCard - 16)]
        for level in DrillLevel.allCases {
            for answer in answers(concept) {
                let why = { ConceptReveal(concept: concept, seed: seed, index: 0, level: level, input: answer,
                                          openerEquityPct: concept == .rangeAdvantage ? 54.2 : nil, language: $0)?.why }
                for slot in slots { parity.add("\(concept) \(seed) \(level)", slot, why) }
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
