import XCTest
import GlassTableDrills
@testable import GlassTable

final class PracticePeriodsTests: XCTestCase {
    func testPeriodsOverlapOnlyTodayAndIgnoreOtherLanes() {
        func summary(_ date: String, language: String = "ko") -> DailyPracticeSummary {
            var row = DailyPracticeSummary(key: DailyPracticeKey(
                day: DayKey(raw: date)!, concept: "evLoss", mode: "review",
                formatVersion: 1, language: language, assisted: false))
            row.exact = 1
            row.near = 2
            row.miss = 3
            row.eligibleCorrectCount = 1
            row.eligibleCorrectSeconds = 4
            row.decisionLossBB = 0.5
            row.decisionLossCount = 2
            return row
        }
        let lane = summary("2026-03-15").key
        let rows = ["2026-03-16", "2026-03-15", "2026-03-09", "2026-03-08",
                    "2026-03-02", "2026-03-01"].map { summary($0) }
        let periods = PracticePeriods(rows + [summary("2026-03-15", language: "en")],
                                      lane: lane, today: lane.day)
        XCTAssertEqual(periods.today.total, 6)
        XCTAssertEqual(periods.recent.total, 12)
        XCTAssertEqual(periods.earlier.total, 12)
        XCTAssertEqual(periods.recent.eligibleDays, 2)
        XCTAssertEqual(periods.earlier.eligibleCorrectSeconds, 8)
        XCTAssertEqual(periods.recent.decisionLossBB, 1)
        XCTAssertEqual(periods.earlier.decisionLossCount, 4)
    }
}
