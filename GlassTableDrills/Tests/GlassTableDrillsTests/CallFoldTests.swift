import XCTest
import GlassTableEngine
@testable import GlassTableDrills

final class CallFoldTests: XCTestCase {
    func testDeterministic() {
        XCTAssertEqual(CallFoldSpotGenerator.spot(baseSeed: 11, index: 5),
                       CallFoldSpotGenerator.spot(baseSeed: 11, index: 5))
    }

    func testSpotInvariants() {
        for i in 0..<30 {
            let s = CallFoldSpotGenerator.spot(baseSeed: 11, index: i)
            XCTAssertEqual(s.board.count, 4)
            XCTAssertGreaterThanOrEqual(s.bet, 1)
            XCTAssertTrue((5.0...95.0).contains(s.equityPct), "index \(i): \(s.equityPct)")
            // equityPct must match the engine's exact enumeration.
            let exact = exactEquityHeadsUp(hero: s.hero, villain: s.villain, board: s.board).equity
            XCTAssertEqual(s.equityPct, exact * 100, accuracy: 1e-9)
            XCTAssertEqual(s.correctIsCall,
                           callIsProfitable(equity: exact, toCall: Double(s.bet),
                                            pot: Double(s.pot + s.bet)))
        }
    }

    func testGradeBothWays() {
        let s = CallFoldSpot(hero: Card.parse("AhKh")!, villain: Card.parse("QsQd")!,
                             board: Card.parse("Qh7h2s3c")!, pot: 10, bet: 5, equityPct: 30)
        XCTAssertTrue(s.correctIsCall)  // 30% > required 25%
        XCTAssertEqual(gradeCallFold(userCalls: true, spot: s).band, .spotOn)
        XCTAssertEqual(gradeCallFold(userCalls: false, spot: s).band, .off)
        XCTAssertEqual(gradeCallFold(userCalls: true, spot: s).whyText,
                       "콜하면 전체 팟의 25%를 내가 내요. 무승부 몫을 포함한 팟 지분은 30%라서 콜이 맞아요.")
        XCTAssertEqual(gradeCallFold(userCalls: true, spot: s, language: .english).whyText,
                       "A call pays 25% of the final pot. Your share of the pot, including ties, is 30%, so call.")
    }

    func testFoldSpotWhy() {
        let s = CallFoldSpot(hero: Card.parse("AhKh")!, villain: Card.parse("QsQd")!,
                             board: Card.parse("Qh7h2s3c")!, pot: 10, bet: 5, equityPct: 20)
        XCTAssertFalse(s.correctIsCall)
        XCTAssertEqual(gradeCallFold(userCalls: false, spot: s).whyText,
                       "콜하면 전체 팟의 25%를 내가 내요. 무승부 몫을 포함한 팟 지분은 20%라서 폴드가 맞아요.")
    }

    /// Two shares that round to the same whole number keep the digit that tells them apart:
    /// "25% against 25%, so fold" would look like a wrong answer.
    func testCloseSharesKeepTheDigitThatDecides() throws {
        let s = CallFoldSpot(hero: Card.parse("AhKh")!, villain: Card.parse("QsQd")!,
                             board: Card.parse("Qh7h2s3c")!, pot: 10, bet: 5, equityPct: 24.6)
        XCTAssertFalse(s.correctIsCall)
        for language in LearningLanguage.allCases {
            let why = gradeCallFold(userCalls: false, spot: s, language: language).whyText
            let numbers = try XCTUnwrap(callFoldLessonNumbers(spot: s, language: language))
            for text in [why, numbers] {
                XCTAssertTrue(text.contains("24.6%") && text.contains("25.0%"), text)
            }
        }
    }

    /// The lesson states both numbers before the answer, so the beginner practises the
    /// comparison itself. It names the share, never the choice.
    func testLessonNumbersStateBothSharesButNotTheChoice() {
        let s = CallFoldSpot(hero: Card.parse("AhKh")!, villain: Card.parse("QsQd")!,
                             board: Card.parse("Qh7h2s3c")!, pot: 10, bet: 5, equityPct: 30)
        XCTAssertEqual(callFoldLessonNumbers(spot: s, language: .korean),
                       "끝까지 갔을 때 내 몫 30% · 콜에 필요한 몫 25%")
        XCTAssertEqual(callFoldLessonNumbers(spot: s, language: .english),
                       "Your pot share 30% · The call needs 25%")
    }
}
