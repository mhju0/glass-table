// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import Foundation
import GlassTableEngine

/// One optional hand inferred from a finished Showdown lesson, with no progress of its own.
public struct ShowdownKickerPractice: Identifiable {
    public let id: String
    public let spot: ShowdownSpot

    public init?(following session: NodeSessionSnapshot) {
        guard session.nodeID == "u1-showdown", session.phase == .finished else { return nil }

        for graded in session.answers {
            let answer = graded.answer
            guard graded.concept == Concept.showdown.rawValue,
                  session.concept(at: answer.ordinal) == .showdown,
                  session.level(at: answer.ordinal) == .learn,
                  !answer.isAssisted, answer.band == GradeBand.off.rawValue,
                  case let .integer(choice)? = try? JSONDecoder().decode(SavedDrillInput.self, from: answer.input),
                  (0...2).contains(choice) else { continue }

            // As in the live and restored drills, the first two spots are reserved for teaching.
            let missed = ShowdownSpotGenerator.spot(baseSeed: session.seed, index: answer.ordinal + 2)
            let pair = missed.heroBest
            guard pair.category == 1, pair == missed.villainBest else { continue }
            let winner = missed.winner
            guard winner != 2, winner != choice else { continue }

            let boardCodes = pair.topRank == 9 ? "QcQd8s5h2c" : "9c9d7h5s2d"
            guard let board = Card.parse(boardCodes), let ace = Card.parse("Ah4s"),
                  let king = Card.parse("KsJc") else { return nil }
            let fresh = ShowdownSpot(hero: winner == 1 ? ace : king,
                                     villain: winner == 1 ? king : ace, board: board)
            let freshPair = fresh.heroBest
            guard freshPair.category == 1, freshPair == fresh.villainBest,
                  freshPair.topRank != pair.topRank, fresh.winner == 1 - winner else { return nil }
            self.id = session.id
            self.spot = fresh
            return
        }
        return nil
    }
}
