import Foundation
import Testing
import GlassTableEngine
@testable import GlassTableDrills

struct LearningLanguageTests {
    @Test func englishCountsDropThePluralForExactlyOne() {
        #expect([0, 1, 2].map { DrillTerms.count($0, " chips") } == ["0 chips", "1 chip", "2 chips"])
        #expect(DrillTerms.count(1, " cards") == "1 card")
        // Units without a plural keep their form.
        #expect(DrillTerms.count(1, "%") == "1%")
        #expect([1, 2].map { DrillTerms.count($0, "칩") } == ["1칩", "2칩"])
    }

    @Test func walkthroughStepsStayAlignedAcrossLanguages() {
        for seed: UInt64 in [19, 23, 91, 0x5EED] {
            let korean = Self.walkthroughs(seed: seed, language: .korean)
            let english = Self.walkthroughs(seed: seed, language: .english)
            #expect(Set(korean.keys) == Set(Concept.allCases))
            #expect(Set(english.keys) == Set(Concept.allCases))
            for concept in Concept.allCases {
                guard let ko = korean[concept], let en = english[concept] else { continue }
                #expect(ko.count == en.count, "\(concept) seed \(seed): KO \(ko.count), EN \(en.count)")
                for index in 0..<min(ko.count, en.count) {
                    #expect(sameTeachingFocus(ko[index].focus, en[index].focus),
                            "\(concept) seed \(seed) beat \(index): focus differs")
                    #expect(ko[index].highlight == en[index].highlight,
                            "\(concept) seed \(seed) beat \(index): highlight differs")
                    #expect(ko[index].struck == en[index].struck,
                            "\(concept) seed \(seed) beat \(index): struck differs")
                }
            }
        }
    }

    private func sameTeachingFocus(_ lhs: BeatFocus, _ rhs: BeatFocus) -> Bool {
        switch (lhs, rhs) {
        case (.none, .none), (.table, .table): return true
        case let (.grid(a), .grid(b)): return a == b
        case let (.rangeGrid(a, ah), .rangeGrid(b, bh)): return a == b && ah == bh
        case let (.actionList(a, al), .actionList(b, bl)): return a.count == b.count && al == bl
        case let (.buckets(a), .buckets(b)):
            return a.map(\.distribution) == b.map(\.distribution)
        case let (.defendChart(a, ah), .defendChart(b, bh)): return a == b && ah == bh
        case let (.seats(a, am, aa), .seats(b, bm, ba)): return a == b && am == bm && aa == ba
        default: return false
        }
    }

    static func walkthroughs(seed: UInt64, language: LearningLanguage) -> [Concept: [Beat]] {
        let bet = BetSpotGenerator.spot(baseSeed: seed, index: 0)
        return [
            .showdown: BeatScript.showdown(ShowdownSpotGenerator.spot(baseSeed: seed, index: 0), language: language),
            .potMath: BeatScript.potMath(PotMathSpotGenerator.spot(baseSeed: seed, index: 0), language: language),
            .position: BeatScript.position(PositionSpotGenerator.spot(baseSeed: seed, index: 0), language: language),
            .combos: BeatScript.combos(BlockerSpotGenerator.spot(baseSeed: seed, index: 0), language: language),
            .potOdds: BeatScript.potOdds(bet, language: language),
            .outs: BeatScript.outs(OutsSpotGenerator.spot(baseSeed: seed, index: 0), language: language),
            .equitySense: BeatScript.equitySense(EquitySenseSpotGenerator.spot(baseSeed: seed, index: 0), language: language),
            .evCall: BeatScript.evCall(EVCallSpotGenerator.spot(baseSeed: seed, index: 0), language: language),
            .callFold: BeatScript.callFold(CallFoldSpotGenerator.spot(baseSeed: seed, index: 0), language: language),
            .rangeNotation: BeatScript.rangeNotation(RangeNotationSpotGenerator.spot(baseSeed: seed, index: 0), language: language),
            .rfi: BeatScript.rfi(RFISpotGenerator.spot(baseSeed: seed, index: 0), language: language),
            .rangeRead: BeatScript.rangeRead(RangeReadSpotGenerator.spot(baseSeed: seed, index: 0), language: language),
            .hitFrequency: BeatScript.hitFrequency(HitFrequencySpotGenerator.spot(baseSeed: seed, index: 0), language: language),
            .rangeAdvantage: BeatScript.rangeAdvantage(RangeAdvantageSpotGenerator.spot(baseSeed: seed, index: 0), language: language),
            .evLoss: BeatScript.evLoss(EVLossSpotGenerator.spot(baseSeed: seed, index: 0), language: language),
            .actionRead: BeatScript.actionRead(ActionReadSpotGenerator.spot(baseSeed: seed, index: 0), language: language),
            .defend: BeatScript.defend(DefendSpotGenerator.spot(baseSeed: seed, index: 0), language: language),
            .mdf: BeatScript.mdf(bet, language: language),
        ]
    }

    @Test func handClassPlainNameUsesCardFaceRanksAndParticles() {
        let t8o = HandClass(high: 10, low: 8, suited: false)!
        let a9s = HandClass(high: 14, low: 9, suited: true)!
        let tens = HandClass(high: 10, low: 10, suited: false)!
        #expect(t8o.plainName(in: .korean) == "10과 8 · 서로 다른 무늬")
        #expect(t8o.plainName(in: .english) == "10 and 8, different suits")
        #expect(a9s.plainName(in: .korean) == "A와 9 · 같은 무늬")
        #expect(a9s.plainName(in: .english) == "A and 9, same suit")
        #expect(tens.plainName(in: .korean) == "10 두 장")
        #expect(tens.plainName(in: .english) == "10-10 pair")
    }

    @Test func everyConceptHasEnglishWorkedExample() {
        let seed: UInt64 = 19
        let bet = BetSpotGenerator.spot(baseSeed: seed, index: 0)
        let examples: [(Concept, [Beat])] = [
            (.showdown, BeatScript.showdown(ShowdownSpotGenerator.spot(baseSeed: seed, index: 0), language: .english)),
            (.potMath, BeatScript.potMath(PotMathSpotGenerator.spot(baseSeed: seed, index: 0), language: .english)),
            (.position, BeatScript.position(PositionSpotGenerator.spot(baseSeed: seed, index: 0), language: .english)),
            (.combos, BeatScript.combos(BlockerSpotGenerator.spot(baseSeed: seed, index: 0), language: .english)),
            (.potOdds, BeatScript.potOdds(bet, language: .english)),
            (.outs, BeatScript.outs(OutsSpotGenerator.spot(baseSeed: seed, index: 0), language: .english)),
            (.equitySense, BeatScript.equitySense(EquitySenseSpotGenerator.spot(baseSeed: seed, index: 0), language: .english)),
            (.evCall, BeatScript.evCall(EVCallSpotGenerator.spot(baseSeed: seed, index: 0), language: .english)),
            (.callFold, BeatScript.callFold(CallFoldSpotGenerator.spot(baseSeed: seed, index: 0), language: .english)),
            (.rangeNotation, BeatScript.rangeNotation(RangeNotationSpotGenerator.spot(baseSeed: seed, index: 0), language: .english)),
            (.rfi, BeatScript.rfi(RFISpotGenerator.spot(baseSeed: seed, index: 0), language: .english)),
            (.rangeRead, BeatScript.rangeRead(RangeReadSpotGenerator.spot(baseSeed: seed, index: 0), language: .english)),
            (.hitFrequency, BeatScript.hitFrequency(HitFrequencySpotGenerator.spot(baseSeed: seed, index: 0), language: .english)),
            (.rangeAdvantage, BeatScript.rangeAdvantage(RangeAdvantageSpotGenerator.spot(baseSeed: seed, index: 0), language: .english)),
            (.evLoss, BeatScript.evLoss(EVLossSpotGenerator.spot(baseSeed: seed, index: 0), language: .english)),
            (.actionRead, BeatScript.actionRead(ActionReadSpotGenerator.spot(baseSeed: seed, index: 0), language: .english)),
            (.defend, BeatScript.defend(DefendSpotGenerator.spot(baseSeed: seed, index: 0), language: .english)),
            (.mdf, BeatScript.mdf(bet, language: .english)),
        ]
        #expect(Set(examples.map(\.0)) == Set(Concept.allCases))
        for (concept, beats) in examples {
            #expect(!beats.isEmpty, "\(concept)")
            for beat in beats {
                let copy = [beat.caption, beat.value ?? "", beat.detail ?? ""].joined(separator: " ")
                #expect(!copy.isEmpty, "\(concept)")
                #expect(copy.range(of: #"[가-힣]"#, options: .regularExpression) == nil,
                        "\(concept): \(copy)")
            }
        }
    }

    @Test func localizedGradesKeepTheSameFactsAndOutcome() {
        let showdown = FirstLesson.example
        let ko = gradeShowdown(answer: 0, spot: showdown)
        let en = gradeShowdown(answer: 0, spot: showdown, language: .english)
        #expect(ko.band == en.band)
        #expect(ko.winner == en.winner)
        #expect(en.whyText.contains("beats"))
        #expect(en.heroName.contains("Pair"))

        let pot = PotMathSpot(actions: [.blinds(sb: 1, bb: 2),
                                        .raiseTo(actor: .opener, total: 5, alreadyIn: 0),
                                        .call(actor: .bb, amount: 3)], question: .potNow)
        let potKO = gradePotMath(answer: pot.correctAnswer, spot: pot)
        let potEN = gradePotMath(answer: pot.correctAnswer, spot: pot, language: .english)
        #expect(potKO.correct == potEN.correct)
        #expect(potKO.band == potEN.band)
        #expect(potEN.whyText.contains("raises"))
        #expect(potEN.whyText.contains("Pot now: \(pot.pot) chips"))
    }

    @Test func englishTerminologyUsesSemanticCategories() {
        #expect(DrillTerms.madeHand(.draw, in: .english) == "Draw")
        #expect(DrillTerms.action(.threeBet, in: .english) == "3-bet")
        #expect(DrillTerms.tendency(.connectors, in: .english) == "Hands close in rank")
        #expect(DrillTerms.suit(2, in: .english) == "hearts")
        #expect(DrillTerms.hand(FirstLesson.example.heroBest, in: .english).contains("Pair"))
    }

    @Test func everyConceptHasAnEnglishReveal() {
        let seed: UInt64 = 23
        let estimate = Estimate(point: 50, lo: 40, hi: 60)
        let bet = BetSpotGenerator.spot(baseSeed: seed, index: 0)
        let pot = PotMathSpotGenerator.spot(baseSeed: seed, index: 0)
        let rangeAdvantage = RangeAdvantageSpotGenerator.spot(baseSeed: seed, index: 0)
        let examples: [(Concept, String)] = [
            (.showdown, gradeShowdown(answer: 0, spot: ShowdownSpotGenerator.spot(baseSeed: seed, index: 0), language: .english).whyText),
            (.potMath, gradePotMath(answer: pot.correctAnswer, spot: pot, language: .english).whyText),
            (.position, gradePosition(answer: 0, spot: PositionSpotGenerator.spot(baseSeed: seed, index: 0), language: .english).whyText),
            (.combos, gradeBlocker(estimate: 0, spot: BlockerSpotGenerator.spot(baseSeed: seed, index: 0), language: .english).whyText),
            (.potOdds, gradePotOdds(estimatePct: 50, spot: bet, language: .english).whyText),
            (.outs, gradeOuts(estimate: 0, spot: OutsSpotGenerator.spot(baseSeed: seed, index: 0), language: .english).whyText),
            (.equitySense, gradeEquitySense(estimate: estimate, spot: EquitySenseSpotGenerator.spot(baseSeed: seed, index: 0), language: .english).whyText),
            (.evCall, gradeEVCall(estimate: estimate, spot: EVCallSpotGenerator.spot(baseSeed: seed, index: 0), language: .english).whyText),
            (.callFold, gradeCallFold(userCalls: true, spot: CallFoldSpotGenerator.spot(baseSeed: seed, index: 0), language: .english).whyText),
            (.rangeNotation, gradeRangeNotation(estimate: 0, spot: RangeNotationSpotGenerator.spot(baseSeed: seed, index: 0), language: .english).whyText),
            (.rfi, gradeRFI(userOpens: true, spot: RFISpotGenerator.spot(baseSeed: seed, index: 0), language: .english).whyText),
            (.rangeRead, gradeRangeRead(estimate: RangeEstimate(width: 30), spot: RangeReadSpotGenerator.spot(baseSeed: seed, index: 0), language: .english).whyText),
            (.hitFrequency, gradeHitFrequency(estimate: estimate, spot: HitFrequencySpotGenerator.spot(baseSeed: seed, index: 0), language: .english).whyText),
            (.rangeAdvantage, gradeRangeAdvantage(estimate: estimate, spot: rangeAdvantage,
                                                   openerEquityPct: rangeAdvantage.openerEquityPct,
                                                   language: .english).whyText),
            (.evLoss, gradeEVLoss(userCalls: true, spot: EVLossSpotGenerator.spot(baseSeed: seed, index: 0), language: .english).whyText),
            (.actionRead, gradeActionRead(estimate: estimate, spot: ActionReadSpotGenerator.spot(baseSeed: seed, index: 0), language: .english).whyText),
            (.defend, gradeDefend(chosen: .call, spot: DefendSpotGenerator.spot(baseSeed: seed, index: 0), language: .english).whyText),
            (.mdf, gradeMDF(estimatePct: 50, spot: bet, language: .english).whyText),
        ]
        #expect(Set(examples.map(\.0)) == Set(Concept.allCases))
        for (concept, copy) in examples {
            #expect(!copy.isEmpty, "\(concept)")
            #expect(copy.range(of: #"[가-힣]"#, options: .regularExpression) == nil,
                    "\(concept): \(copy)")
        }
    }
}

/// One seat has one name: the table ring's, wherever a text names the seat.
@Test func seatsKeepTheirNameFromTheRingWithThePokerTermBesideIt() {
    #expect(Position.utg1.plainName(in: .english) == "Second seat (UTG+1)")
    #expect(Position.hj.plainName(in: .korean) == "네 번째 자리 (HJ)")
    #expect(Position.btn.plainName(in: .english) == "Dealer (BTN)")
    #expect(Position.hj.nameInSentence(in: .english) == "the fourth seat (HJ)")
    #expect(Position.co.nameInSentence(in: .english) == "the seat before the dealer (CO)")
    #expect(Position.btn.nameInSentence(in: .korean) == "딜러 자리(BTN)")
    #expect(Position.sb.nameInSentence(in: .korean) == "스몰 블라인드(SB)")
    for language in [LearningLanguage.korean, .english] {
        #expect(Set(Position.allCases.map { $0.plainName(in: language) }).count == Position.allCases.count)
        for seat in Position.allCases {
            let ring = seat.seatName(in: language).replacingOccurrences(of: "\n", with: " ")
            #expect(seat.plainName(in: language) == "\(ring) (\(seat.rawValue))")
            #expect(seat.nameInSentence(in: language).hasSuffix("(\(seat.rawValue))"))
        }
    }
}

@Test func everyLessonCarriesItsPokerTermAndEveryTrackItsName() {
    for language in [LearningLanguage.korean, .english] {
        #expect(Set(Concept.allCases.map { $0.term(in: language) }).count == Concept.allCases.count)
        #expect(Set(LearningTrack.ID.allCases.map { $0.title(in: language) }).count == 5)
        for concept in Concept.allCases {
            #expect(concept.term(in: language) != ConceptIntroduction.make(concept, language: language).title,
                    "The tag adds the term; it must not repeat the everyday title")
        }
    }
    #expect(Concept.potOdds.term(in: .english) == "Pot odds")
    #expect(Concept.potOdds.term(in: .korean) == "팟 오즈")
}

/// Made-hand groups and range shapes are labels on bars and chips, and lowercase
/// inside an English sentence.
@Test func handGroupsAreLowercaseInsideASentence() {
    #expect(MadeHand.allCases.map { DrillTerms.madeHand($0, in: .english) }
            == MadeHand.allCases.map { DrillTerms.madeHandInSentence($0, in: .english).prefix(1).uppercased()
                                       + DrillTerms.madeHandInSentence($0, in: .english).dropFirst() })
    #expect([MadeHand.air, .weakPair, .topPair, .strong, .draw].map { DrillTerms.madeHandInSentence($0, in: .english) }
            == ["no pair", "weak pair", "top pair", "two pair or better", "draw"])
    #expect(DrillTerms.madeHand(.topPair, in: .english) == "Top pair")
    #expect(DrillTerms.madeHandInSentence(.topPair, in: .korean) == MadeHand.topPair.korean)
    #expect([RangeTendency.pairs, .suited, .offsuitBroadway, .connectors].map { DrillTerms.tendencyInSentence($0, in: .english) }
            == ["pairs", "same-suit hands", "offsuit high cards", "hands close in rank"])
    #expect(DrillTerms.tendency(.suited, in: .english) == "Same-suit hands")

    let groups = MadeHand.allCases.map { DrillTerms.madeHandInSentence($0, in: .english) }
    for seed: UInt64 in [1, 7, 19, 23, 91, 0x5EED] {
        let advantage = RangeAdvantageSpotGenerator.spot(baseSeed: seed, index: 0)
        let why = gradeRangeAdvantage(estimate: Estimate(point: 50, lo: 40, hi: 60), spot: advantage,
                                      openerEquityPct: 50, language: .english).whyText
        #expect(groups.contains { why.contains("Biggest gap: \($0)") }, "\(why)")

        let read = ActionReadSpotGenerator.spot(baseSeed: seed, index: 0)
        let readWhy = gradeActionRead(estimate: Estimate(point: 50, lo: 40, hi: 60), spot: read, language: .english).whyText
        let acted = read.acted.distribution
        let held = MadeHand.allCases.filter { acted.share($0) > 0 }.map { DrillTerms.madeHandInSentence($0, in: .english) }
        #expect(readWhy.contains(held.count == MadeHand.allCases.count ? "Every kind of hand is still possible."
                                 : "Hands left after the \(read.action == .bet ? "bet" : "check"):\n\(held.joined(separator: ", "))"),
                "\(readWhy)")
        #expect(read.actedBucketList(in: .english).first?.isUppercase == true, "The beat label stays capitalized")

        let leans = BeatScript.rangeRead(RangeReadSpotGenerator.spot(baseSeed: seed, index: 0), language: .english)
            .first { $0.caption == "Where it leans" }
        if let leans, let value = leans.value {
            #expect(value.first?.isUppercase == true)
            #expect(leans.detail?.hasPrefix("\(value) make up ") == true, "\(leans.detail ?? "")")
        }
    }
}
