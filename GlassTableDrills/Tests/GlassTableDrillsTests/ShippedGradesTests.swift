// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import XCTest
import GlassTableEngine
@testable import GlassTableDrills

/// Opening a progress file grades every saved answer again, and one that comes out
/// differently sends the whole file to the recovery screen. `shipped-grades.tsv` holds what
/// the code of 1.1 (tag `v1.1-43`) said about answers at the edges of its grades, for every
/// skill and step; 1.0 and 1.2 (44) said the same. That code wrote the rows, so a failure
/// means that a rule or a deal has changed under people who already have such a file.
final class ShippedGradesTests: XCTestCase {
    private struct Answer {
        let input: SavedDrillInput, band: String, evLoss: Double?
    }
    private struct Deal {
        let concept: Concept, level: DrillLevel, seed: UInt64, index: Int, truth: Double?
        let answers: [Answer]

        func accepts(_ answer: Answer, band: String) -> Bool {
            var interval: IntervalAnswer?
            if case let .interval(point, lo, hi) = answer.input, let truth {
                interval = IntervalAnswer(point: point, lo: lo, hi: hi, truth: truth)
            }
            return answer.input.isValid(for: concept) && SavedDrillScore.matches(
                concept: concept, seed: seed, index: index, level: level, input: answer.input,
                reveal: SavedDrillReveal(band: band, interval: interval, evLoss: answer.evLoss))
        }
    }

    /// "36" is a number, "yes" and "no" a choice, "50~10" an estimate and its half width;
    /// "20", "20+all", "20+1" and "20-6" are a range width with no, all or one tendency, or
    /// below its top hands.
    private func input(_ text: String, for concept: Concept) throws -> SavedDrillInput {
        if text == "yes" || text == "no" { return .boolean(text == "yes") }
        switch concept {
        case .defend:
            return .action(text)
        case .rangeRead:
            let parts = text.split(whereSeparator: { "+-".contains($0) }).map(String.init)
            let width = try XCTUnwrap(Double(parts[0])), all = RangeTendency.allCases.map(\.rawValue)
            if text.contains("-") {
                return .rangeBand(width: width, excludedTop: try XCTUnwrap(Double(parts[1])), tendencies: [])
            }
            guard parts.count > 1 else { return .range(width: width, tendencies: []) }
            return .range(width: width, tendencies: try parts[1] == "all" ? all : [all[XCTUnwrap(Int(parts[1]))]])
        case .equitySense, .evCall, .hitFrequency, .rangeAdvantage, .actionRead:
            let parts = text.split(separator: "~").compactMap { Double($0) }
            let least = concept == .evCall ? -100.0 : 0
            return .interval(point: parts[0], lo: max(least, parts[0] - parts[1]), hi: min(100, parts[0] + parts[1]))
        default:
            return .integer(try XCTUnwrap(Int(text)))
        }
    }

    private func deals() throws -> [Deal] {
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("Fixtures/shipped-grades.tsv")
        return try String(contentsOf: file, encoding: .utf8).split(separator: "\n").map { line in
            let cells = line.split(separator: "\t").map(String.init)
            let concept = try XCTUnwrap(Concept(rawValue: cells[0]))
            return Deal(
                concept: concept, level: try XCTUnwrap(Int(cells[1]).flatMap(DrillLevel.init(rawValue:))),
                seed: try XCTUnwrap(UInt64(cells[2])), index: try XCTUnwrap(Int(cells[3])), truth: Double(cells[4]),
                answers: try cells[5].split(separator: " ").map { item in
                    let parts = item.split(whereSeparator: { "=/".contains($0) }).map(String.init)
                    return Answer(input: try input(parts[0], for: concept), band: parts[1],
                                  evLoss: parts.count > 2 ? Double(parts[2]) : nil)
                })
        }
    }

    func testAnswersGradedByVersionOnePointOneAreStillAccepted() throws {
        let deals = try deals()
        XCTAssertEqual(Set(deals.map(\.concept)), Set(Concept.allCases))
        for deal in deals {
            let place = "\(deal.concept) step \(deal.level.rawValue), seed \(deal.seed), question \(deal.index)"
            for answer in deal.answers where !deal.accepts(answer, band: answer.band) {
                XCTFail("\(place): \(answer.input) was \(answer.band) in 1.1 and is refused now")
            }
            // The same answer under another grade must be refused, or the check above proves nothing.
            if let first = deal.answers.first {
                XCTAssertFalse(deal.accepts(first, band: first.band == "close" ? "off" : "close"), place)
            }
        }
    }
}
