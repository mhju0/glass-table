// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import GlassTableEngine
import XCTest
@testable import GlassTableDrills

final class CardOwnershipPickTests: XCTestCase {
    private func cards(_ tokens: String) -> [Card] { Card.parse(tokens)! }

    private var privatePick: CardOwnershipPick {
        CardOwnershipPick(target: .privateCards, mine: cards("Qh4c"), shared: cards("2s5d8c"))
    }

    func testCheckStaysOffUntilTheRequiredCountIsPicked() {
        var attempt = CardOwnershipAttempt(pick: privatePick)
        XCTAssertEqual(attempt.pick.required, 2)
        XCTAssertFalse(attempt.canCheck)
        XCTAssertNil(attempt.check())
        XCTAssertTrue(attempt.toggle(cards("Qh")[0]))
        XCTAssertFalse(attempt.canCheck)
        XCTAssertTrue(attempt.toggle(cards("2s")[0]))
        XCTAssertTrue(attempt.canCheck)
        // A full pick ignores a third card until one is unpicked.
        XCTAssertFalse(attempt.toggle(cards("5d")[0]))
        XCTAssertEqual(attempt.picked, Set(cards("Qh2s")))
        XCTAssertTrue(attempt.toggle(cards("2s")[0]))
        XCTAssertEqual(attempt.picked, Set(cards("Qh")))
        // The face-down opponent cards and cards off the table can't be picked.
        XCTAssertFalse(attempt.toggle(cards("Ad")[0]))
    }

    func testRightPickIsCorrectAndLocksTheTable() {
        var attempt = CardOwnershipAttempt(pick: privatePick)
        attempt.toggle(cards("4c")[0])
        attempt.toggle(cards("Qh")[0])
        XCTAssertEqual(attempt.check(), true)
        XCTAssertEqual(attempt.phase, .correct)
        XCTAssertFalse(attempt.toggle(cards("2s")[0]))
        XCTAssertFalse(attempt.canCheck)
    }

    func testWrongPickNamesOnlyTheWrongCards() {
        var attempt = CardOwnershipAttempt(pick: privatePick)
        attempt.toggle(cards("Qh")[0])
        attempt.toggle(cards("5d")[0])
        XCTAssertEqual(attempt.check(), false)
        XCTAssertEqual(attempt.phase, .wrong(Set(cards("5d"))))
    }

    func testTryAgainKeepsTheRightPicksAndClearsTheWrongOnes() {
        var attempt = CardOwnershipAttempt(pick: privatePick)
        attempt.toggle(cards("Qh")[0])
        attempt.toggle(cards("5d")[0])
        attempt.check()
        attempt.tryAgain()
        XCTAssertEqual(attempt.phase, .picking)
        XCTAssertEqual(attempt.picked, Set(cards("Qh")))
        XCTAssertFalse(attempt.canCheck)
        attempt.toggle(cards("4c")[0])
        XCTAssertEqual(attempt.check(), true)
        XCTAssertEqual(attempt.picked, Set(cards("Qh4c")))
    }

    func testSharedTargetNeedsEveryMiddleCard() {
        let pick = CardOwnershipPick(target: .sharedCards, mine: cards("6sJd"), shared: cards("4s7h9dKh"))
        var attempt = CardOwnershipAttempt(pick: pick)
        XCTAssertEqual(pick.required, 4)
        for card in cards("4s7h9dJd") { attempt.toggle(card) }
        XCTAssertEqual(attempt.check(), false)
        XCTAssertEqual(attempt.phase, .wrong(Set(cards("Jd"))))
        attempt.tryAgain()
        XCTAssertEqual(attempt.picked, Set(cards("4s7h9d")))
        attempt.toggle(cards("Kh")[0])
        XCTAssertEqual(attempt.check(), true)
    }

    func testRestoringASavedAnswer() {
        let right = CardOwnershipAttempt(pick: privatePick, restoring: true)
        XCTAssertEqual(right.phase, .correct)
        XCTAssertEqual(right.picked, privatePick.answer)
        var missed = CardOwnershipAttempt(pick: privatePick, restoring: false)
        XCTAssertEqual(missed.phase, .wrong([]))
        missed.tryAgain()
        XCTAssertEqual(missed.phase, .picking)
        XCTAssertTrue(missed.picked.isEmpty)
        XCTAssertEqual(CardOwnershipAttempt(pick: privatePick, restoring: nil).phase, .picking)
    }

    func testCheckedPickRecordsTheSameChoiceIndexAsTheOldButtons() {
        XCTAssertEqual(CardOwnershipAttempt.choice(correct: true, rightIndex: 1, choiceCount: 2), 1)
        XCTAssertEqual(CardOwnershipAttempt.choice(correct: false, rightIndex: 1, choiceCount: 2), 0)
        XCTAssertEqual(CardOwnershipAttempt.choice(correct: false, rightIndex: 0, choiceCount: 2), 1)
    }

    /// Every converted question keeps its cards, answer and scoring: the right choice is
    /// the label that names the pick's target.
    func testEveryOwnershipQuestionTapsTheTable() throws {
        let unitA = UnitALesson.allCases.flatMap { UnitAContentV1.activities(for: $0) }
        let picked = unitA.filter { $0.pick != nil }
        XCTAssertEqual(picked.map(\.id), ["A1-01", "A1-04", "A5-01"])
        for activity in picked {
            let pick = try XCTUnwrap(activity.pick)
            let right = try XCTUnwrap(activity.rightIndex)
            let label = activity.options(in: .english)[right]
            XCTAssertEqual(label, pick.target == .privateCards ? "Your cards" : "Shared cards", activity.id)
            XCTAssertEqual(pick.mine, activity.cards.first { $0.role == .mine }?.cards)
            XCTAssertEqual(pick.shared, activity.cards.first { $0.role == .shared }?.cards)
            XCTAssertEqual(activity.pickChoice(correct: true), right)
            XCTAssertNotEqual(activity.pickChoice(correct: false), right)
            for language in LearningLanguage.allCases {
                XCTAssertFalse(activity.title(in: language).contains("\n"))
                XCTAssertFalse(pick.feedback(correct: false, in: language).isEmpty)
            }
        }
        // Questions that are not about ownership keep their buttons.
        XCTAssertTrue(unitA.filter { $0.pick == nil }.allSatisfy { !$0.title(in: .english).hasPrefix("Tap") })

        for variant in 0..<CourseReviewContent.variantCount(for: .privateCards) {
            let activity = try XCTUnwrap(CourseReviewContent.activity(for: .privateCards, variant: variant))
            let pick = try XCTUnwrap(activity.pick, activity.id)
            let right = try XCTUnwrap(activity.correctChoice)
            XCTAssertEqual(activity.choices(in: .english)[right],
                           pick.target == .privateCards ? "Your cards" : "Shared cards")
            XCTAssertEqual(pick.mine, activity.learner)
            XCTAssertEqual(pick.shared, activity.board)
            XCTAssertEqual(activity.pickChoice(correct: true), right)
        }
    }

    func testPickedQuestionScoresLikeTheOldChoice() throws {
        var unit = UnitAProgress()
        unit.apply(.advance)
        let activity = try XCTUnwrap(unit.activity)
        XCTAssertEqual(activity.id, "A1-01")
        let wrong = try XCTUnwrap(activity.pickChoice(correct: false))
        XCTAssertTrue(unit.apply(.select(wrong)))
        XCTAssertTrue(unit.apply(.submit))
        XCTAssertEqual(unit.answeredCorrectly, false)
        XCTAssertEqual(unit.firstRight, 0)
    }
}
