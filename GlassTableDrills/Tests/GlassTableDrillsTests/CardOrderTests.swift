// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import GlassTableEngine
@testable import GlassTableDrills
import XCTest

final class CardOrderTests: XCTestCase {
    /// Two cards named side by side in a lesson are a hand, and a hand reads higher card first, the
    /// order in which every screen draws it. Longer rows are boards or lists of single cards.
    func testLessonTextsNameTheHigherCardFirst() throws {
        let card = "(?:10|[2-9JQKA])[♠♥♦♣]"
        let pair = try NSRegularExpression(pattern: "(?<![♠♥♦♣] )(\(card)) (\(card))(?! \(card))")
        func rank(_ name: String) -> Int {
            ["10": 10, "J": 11, "Q": 12, "K": 13, "A": 14][String(name.dropLast())] ?? Int(name.dropLast()) ?? 0
        }
        var wrong: Set<String> = [], named = 0
        func check(_ shown: String?, _ id: String) {
            let text = (shown ?? "").replacingOccurrences(of: "\u{FE0E}", with: "")
            for match in pair.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
                let names = (1...2).map { String(text[Range(match.range(at: $0), in: text)!]) }
                named += 1
                if rank(names[0]) < rank(names[1]) { wrong.insert("\(id): \(names.joined(separator: " "))") }
            }
        }
        for unit in TableCourseUnit.allCases {
            for activity in unit.lessons.flatMap({ unit.activities(for: $0) }) {
                for language in LearningLanguage.allCases {
                    check(activity.title(in: language), activity.id)
                    check(activity.prompt(in: language), activity.id)
                    check(activity.explanation(in: language), activity.id)
                    activity.choices(in: language).forEach { check($0, activity.id) }
                    for row in [activity.evidence, activity.revealedEvidence].compactMap({ $0 }).flatMap(\.rows) {
                        check(row.value.text(in: language), activity.id)
                    }
                }
            }
        }
        XCTAssertGreaterThan(named, 100)
        XCTAssertEqual(wrong.sorted(), [])
    }

    /// The course's evidence panel draws "Your cards" as a hand, so it must never hold a longer row
    /// whose places mean something.
    func testEvidencePanelsHoldWholeHands() {
        for unit in TableCourseUnit.allCases {
            for activity in unit.lessons.flatMap({ unit.activities(for: $0) }) {
                for panel in [activity.evidence, activity.revealedEvidence].compactMap({ $0 }) {
                    XCTAssertTrue([0, 2].contains(panel.cards.count), activity.id)
                    XCTAssertTrue([0, 2].contains(panel.opponent.count), activity.id)
                }
            }
        }
    }

    func testUnitAReordersHandsAndLeavesSharedCards() {
        let hand = Card.parse("3c7h")!, board = Card.parse("6h9sTdKs2c")!
        XCTAssertEqual(UnitACardGroup(role: .mine, cards: hand, highlighted: [hand[0]]).inReadingOrder,
                       UnitACardGroup(role: .mine, cards: [hand[1], hand[0]], highlighted: [hand[0]]))
        XCTAssertEqual(UnitACardGroup(role: .shared, cards: board, highlighted: []).inReadingOrder.cards, board)
        XCTAssertEqual(["3c", "7h"].highCardFirst, ["7h", "3c"])
        XCTAssertEqual(Card.parse("8h8s")!.highCardFirst, Card.parse("8s8h")!)
    }
}
