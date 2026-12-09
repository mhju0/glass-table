// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import XCTest
@testable import GlassTableDrills

final class DailyHandTests: XCTestCase {
    private func day(_ raw: String) -> DayKey { DayKey(raw: raw)! }

    func testSeedHashIsStableAcrossRuns() {
        XCTAssertEqual(DailyHand.fnv1a64("2026-12-10"), 0x185e1b4c1342f7a5)
        XCTAssertEqual(DailyHand.seed(for: day("2026-12-10")), 2802059853834926204)
    }

    func testSameDateDealsTheSameSpot() {
        XCTAssertEqual(DailyHand.spot(for: day("2026-12-10")), DailyHand.spot(for: day("2026-12-10")))
    }

    func testThirtyDaysGiveMostlyDifferentSpots() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        let start = cal.date(from: DateComponents(year: 2026, month: 12, day: 1))!
        let spots = (0..<30).map { offset -> CallFoldSpot in
            DailyHand.spot(for: DayKey(cal.date(byAdding: .day, value: offset, to: start)!, calendar: cal))
        }
        let distinct = Set(spots.map { "\($0.hero)\($0.villain)\($0.board)\($0.pot)\($0.bet)" })
        XCTAssertGreaterThanOrEqual(distinct.count, 25)
    }

    func testSolvedDaysRoundTripAndKeepOnlyTheLastSixty() throws {
        var state = ProgressState()
        state.markDailyHandSolved(day("2026-12-10"))
        state.markDailyHandSolved(day("2026-12-10"))
        XCTAssertEqual(state.dailyHandDays, [day("2026-12-10")])
        let decoded = try JSONDecoder().decode(ProgressState.self, from: JSONEncoder().encode(state))
        XCTAssertEqual(decoded.dailyHandDays, state.dailyHandDays)
        XCTAssertTrue(decoded.solvedDailyHand(on: day("2026-12-10")))

        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        let start = cal.date(from: DateComponents(year: 2027, month: 1, day: 1))!
        for offset in 0..<75 {
            state.markDailyHandSolved(DayKey(cal.date(byAdding: .day, value: offset, to: start)!, calendar: cal))
        }
        XCTAssertEqual(state.dailyHandDays?.count, DailyHand.solvedDaysCap)
        XCTAssertEqual(state.dailyHandDays?.last, DayKey(cal.date(byAdding: .day, value: 74, to: start)!, calendar: cal))
        XCTAssertFalse(state.solvedDailyHand(on: day("2027-01-01")))
    }

    func testStoreRejectsAnUncappedOrUnsortedList() throws {
        var state = ProgressState()
        state.dailyHandDays = [day("2026-12-10"), day("2026-12-09")]
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let s = ProgressionStore(url: dir.appendingPathComponent("progress.json"))
        XCTAssertThrowsError(try s.exportData(state))
    }
}
