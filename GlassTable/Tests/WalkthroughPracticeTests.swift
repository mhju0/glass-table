import XCTest
import GlassTableDrills
import GlassTableEngine
@testable import GlassTable

final class WalkthroughPracticeTests: XCTestCase {
    /// Every worked example asks the learner to reveal one value, so each concept's
    /// script must carry a value after its opening step, in both languages and on
    /// whatever spot the seed deals.
    func testEveryConceptExampleHasAStepToReveal() {
        for concept in Concept.allCases {
            for language in [LearningLanguage.korean, .english] {
                for seed: UInt64 in [0, 1, 0x7EAC, 0xBEEF, 12_345] {
                    let beats = Walkthrough.make(concept: concept, seed: seed, index: 0,
                                                 language: language).beats
                    XCTAssertNotNil(WalkthroughView.practiceIndex(in: beats),
                                    "\(concept) \(language) seed \(seed)")
                }
            }
        }
    }

    /// An answer saved at a later step is shown again after a relaunch with the cards and
    /// the numbers it was asked on, not with the first step's (D53).
    func testAReplayedAnswerKeepsTheSpotOfItsStep() {
        for concept in Concept.allCases where DrillLevel.highest(for: concept) > .learn {
            for level in DrillLevel.allCases {
                for index in 0..<8 {
                    let replay = Walkthrough.make(concept: concept, seed: 7, index: index, level: level)
                    let dealt = Self.dealt(concept, seed: 7, index: index, level: level)
                    XCTAssertEqual(replay.rows.map(\.1), dealt.cards, "\(concept) step \(level.rawValue) index \(index)")
                    XCTAssertEqual(replay.beats, dealt.beats, "\(concept) step \(level.rawValue) index \(index)")
                }
            }
        }
    }

    /// What the question itself dealt at that step.
    private static func dealt(_ concept: Concept, seed: UInt64, index: Int,
                              level: DrillLevel) -> (cards: [[Card]], beats: [Beat]) {
        switch concept {
        case .showdown:
            let s = ShowdownSpotGenerator.spot(baseSeed: seed, index: index, level: level)
            return ([s.villain.highCardFirst, s.board, s.hero.highCardFirst], BeatScript.showdown(s))
        case .outs:
            let s = OutsSpotGenerator.spot(baseSeed: seed, index: index, level: level)
            return ([s.villain.highCardFirst, s.board, s.hero.highCardFirst], BeatScript.outs(s))
        case .equitySense:
            let s = EquitySenseSpotGenerator.spot(baseSeed: seed, index: index, level: level)
            return ([s.villain.highCardFirst, s.board, s.hero.highCardFirst], BeatScript.equitySense(s))
        case .callFold:
            let s = CallFoldSpotGenerator.spot(baseSeed: seed, index: index, level: level)
            return ([s.villain.highCardFirst, s.board, s.hero.highCardFirst], BeatScript.callFold(s))
        case .combos:
            let s = BlockerSpotGenerator.spot(baseSeed: seed, index: index, level: level)
            return ([s.removed], BeatScript.combos(s))
        case .potMath:
            return ([], BeatScript.potMath(PotMathSpotGenerator.spot(baseSeed: seed, index: index, level: level)))
        case .position:
            return ([], BeatScript.position(PositionSpotGenerator.spot(baseSeed: seed, index: index, level: level)))
        case .potOdds:
            return ([], BeatScript.potOdds(BetSpotGenerator.spot(baseSeed: seed, index: index, level: level)))
        case .evCall:
            return ([], BeatScript.evCall(EVCallSpotGenerator.spot(baseSeed: seed, index: index, level: level)))
        case .rangeNotation:
            return ([], BeatScript.rangeNotation(RangeNotationSpotGenerator.spot(baseSeed: seed, index: index, level: level)))
        case .rfi:
            let s = RFISpotGenerator.spot(baseSeed: seed, index: index, level: level)
            return ([s.hand.highCardFirst], BeatScript.rfi(s))
        case .rangeRead:
            return ([], BeatScript.rangeRead(RangeReadSpotGenerator.spot(baseSeed: seed, index: index, level: level)))
        case .actionRead:
            let s = ActionReadSpotGenerator.spot(baseSeed: seed, index: index, level: level)
            return ([s.board], BeatScript.actionRead(s))
        case .defend:
            let s = DefendSpotGenerator.spot(baseSeed: seed, index: index, level: level)
            return ([s.hand.highCardFirst], BeatScript.defend(s))
        case .mdf, .hitFrequency, .rangeAdvantage, .evLoss:
            fatalError("\(concept) has later steps now: add it here")
        }
    }
}
