// Copyright (c) 2026 Michael Ju (github.com/mhju0)
@testable import GlassTable
import GlassTableDrills
import XCTest

/// Lines on Progress and Records that are put together from the learner's own numbers. The
/// screens of a test profile show only a few of them.
final class ProgressLineParityTests: XCTestCase {
    private typealias Slot = LineParity.Slot

    /// A topic's line has the card's room without the four stage marks and the row's margins.
    func testTopicLinesWrapAlikeInBothLanguages() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "UTC"))
        let now = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 12, day: 31, hour: 9)))
        let slot = Slot(name: "topic line", face: .regular, size: 12.5, width: 270)
        let hours = [-1, 2, 24] + (1...30).map { $0 * 29 * 24 }
        var parity = try LineParity()
        // Nobody answers a thousand questions without a miss.
        for (total, accuracy) in [(1, 0), (1, 1), (38, 0.38), (38, 1), (128, 0.38), (128, 1), (1204, 0.38), (1204, 0.98)] {
            for due in hours.map({ now.addingTimeInterval(Double($0) * 3600) }) {
                parity.add("topic", slot) { language in
                    RecordsView.answersLine(total: total, accuracy: accuracy, in: language, when: ReviewTiming.text(
                        due: due, now: now, calendar: calendar, language: language))
                }
            }
            parity.add("topic", slot) { RecordsView.answersLine(total: total, accuracy: accuracy, in: $0, when: nil) }
        }
        try parity.check("topic-lines")
    }

    func testSkillsThatAreDueWrapAlikeInBothLanguages() throws {
        var parity = try LineParity()
        for first in Concept.allCases {
            for second in Concept.allCases where second != first {
                for due in [[first, second], [first, second, first]] {
                    parity.add("due", Slot(name: "refresh card", face: .regular, size: 14, width: Slot.card)) {
                        ProgressSummaryView.firstNames(due, language: $0)
                    }
                }
            }
        }
        try parity.check("due-skills")
    }
}
