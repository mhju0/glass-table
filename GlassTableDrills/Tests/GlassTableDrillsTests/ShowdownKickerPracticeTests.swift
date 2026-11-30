// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import XCTest
import GlassTableDrills

final class ShowdownKickerPracticeTests: XCTestCase {
    // Seed 32 deals a pair vs two pair, then a kicker with a pair of tens,
    // then a kicker with a pair of nines. The last two deals have opposite winners.
    private func session(format: Int = Curriculum.sessionFormat, misses: Set<Int> = [0, 1, 2],
                         assisted: Set<Int> = []) throws -> NodeSessionSnapshot {
        let node = try XCTUnwrap(Curriculum.node(id: "u1-showdown"))
        let seed: UInt64 = 32
        let schedule = Curriculum.sessionConcepts(for: node, seed: seed, format: format)
        var session = NodeSessionSnapshot(id: "showdown", nodeID: node.id, seed: seed,
                                          scheduledConcepts: schedule.map(\.rawValue),
                                          phase: .finished, formatVersion: format)
        session.ordinal = schedule.count - 1
        for ordinal in schedule.indices {
            let spot = ShowdownSpotGenerator.spot(baseSeed: seed, index: ordinal + 2)
            let choice = misses.contains(ordinal) ? (spot.winner + 1) % 3 : spot.winner
            let grade = gradeShowdown(answer: choice, spot: spot)
            let input = try JSONEncoder().encode(SavedDrillInput.integer(choice))
            let reveal = try JSONEncoder().encode(SavedDrillReveal(band: grade.band.rawValue))
            session.append(RoundAnswer(attemptID: "answer-\(ordinal)", ordinal: ordinal, band: grade.band,
                                       submittedAt: Date(timeIntervalSince1970: 0), input: input, reveal: reveal,
                                       assisted: assisted.contains(ordinal)), concept: .showdown)
        }
        return session
    }

    func testFirstSoloKickerMissWinsOverEarlierUnrelatedAndLaterEligibleMiss() throws {
        let session = try session()
        let offer = try XCTUnwrap(ShowdownKickerPractice(following: session))
        XCTAssertEqual(offer.id, session.id)
        assertDeal(offer.spot, winner: 0, pairRank: 9)
    }

    func testRestoredLegacySummaryUsesTheAlternateDeal() throws {
        let saved = try session(format: 1, misses: [0, 2])
        let reopened = try JSONDecoder().decode(NodeSessionSnapshot.self, from: JSONEncoder().encode(saved))
        let offer = try XCTUnwrap(ShowdownKickerPractice(following: reopened))
        assertDeal(offer.spot, winner: 1, pairRank: 12)
        XCTAssertEqual(ShowdownKickerPractice(following: saved)?.spot, offer.spot)
    }

    func testAssistedKickerMissLeavesTheNextSoloMissEligible() throws {
        let saved = try session(assisted: [1])
        let offer = try XCTUnwrap(ShowdownKickerPractice(following: saved))
        assertDeal(offer.spot, winner: 1, pairRank: 12)
    }

    func testOfferRequiresFinishedStepOneAndAnIndependentActualMiss() throws {
        XCTAssertNil(ShowdownKickerPractice(following: try session(misses: [0])))
        XCTAssertNil(ShowdownKickerPractice(following: try session(assisted: [1, 2])))
        var saved = try session()
        saved.phase = .reveal
        XCTAssertNil(ShowdownKickerPractice(following: saved))
        saved.phase = .finished
        saved.nodeID = "u1-showdown.2"
        XCTAssertNil(ShowdownKickerPractice(following: saved))
        saved.nodeID = "u1-boss"
        XCTAssertNil(ShowdownKickerPractice(following: saved))

        saved = try session(misses: [1])
        // An answer whose stored band disagrees with its actual choice cannot trigger practice.
        saved.answers[1].answer.input = try JSONEncoder().encode(SavedDrillInput.integer(1))
        XCTAssertNil(ShowdownKickerPractice(following: saved))
    }

    private func assertDeal(_ spot: ShowdownSpot, winner: Int, pairRank: Int,
                            file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(Set(spot.board + spot.hero + spot.villain).count, 9, file: file, line: line)
        XCTAssertEqual(spot.board.filter { $0.rank == pairRank }.count, 2, file: file, line: line)
        XCTAssertEqual(spot.heroBest.category, 1, file: file, line: line)
        XCTAssertEqual(spot.heroBest.topRank, pairRank, file: file, line: line)
        XCTAssertEqual(spot.heroBest, spot.villainBest, file: file, line: line)
        let comparison = BestFivePair(spot)
        XCTAssertEqual(comparison.winner, winner, file: file, line: line)
        XCTAssertEqual(comparison.rows.map { $0.deciding.map(\.rank) },
                       winner == 0 ? [[14], [13]] : [[13], [14]], file: file, line: line)
        for language in [LearningLanguage.english, .korean] {
            let grade = gradeShowdown(answer: winner, spot: spot, language: language)
            XCTAssertEqual(grade.band, .spotOn, file: file, line: line)
            XCTAssertEqual(grade.whyText, comparison.why(in: language), file: file, line: line)
        }
    }
}
