import Foundation
import Testing
@testable import GlassTableDrills

/// D75: quick-start games hide each computer's style until its seat is revealed.
struct HiddenStyleTests {
    static func hiddenTable() throws -> PracticeTableState {
        var table = PracticeTableState(seed: 97, styles: [.tag, .station, .lag], handID: "hidden-styles",
                                       startingStack: 40, handLimit: 10, knockouts: true, hidingStyles: true)
        try table.advanceBots()
        return table
    }

    @Test func randomOpponentsAreThreeDistinctStyles() {
        for seed in 0..<200 {
            let styles = Archetype.randomOpponents(seed: UInt64(seed))
            #expect(styles.count == 3)
            #expect(Set(styles).count == 3)
            #expect(!styles.contains(.casual))
            #expect(styles == Archetype.randomOpponents(seed: UInt64(seed)))
        }
        #expect(Set((0..<200).map { Archetype.randomOpponents(seed: UInt64($0)) }).count > 1)
    }

    @Test func revealPersistsThroughEncodeAndDecode() throws {
        var table = try Self.hiddenTable()
        #expect(table.hidesStyles)
        #expect((1...3).allSatisfy { table.isStyleHidden(seat: $0) })
        try table.revealStyle(seat: 2)
        try table.revealStyle(seat: 2)
        #expect(table.revealedSeats == [2])
        #expect(!table.isStyleHidden(seat: 2) && table.isStyleHidden(seat: 1))
        let decoded = try JSONDecoder().decode(PracticeTableState.self, from: JSONEncoder().encode(table))
        #expect(decoded == table)
        #expect(decoded.revealedSeats == [2])
        try decoded.validate()
        #expect(throws: PracticeTableError.invalidState) { try table.revealStyle(seat: 0) }
        #expect(throws: PracticeTableError.invalidState) { try table.revealStyle(seat: 4) }
    }

    @Test func tablesWithoutTheKeysShowStyles() throws {
        let plain = PracticeTableState(seed: 1, styles: [.tag])
        let json = try #require(String(data: JSONEncoder().encode(plain), encoding: .utf8))
        #expect(!json.contains("stylesStartHidden") && !json.contains("revealedStyleSeats"))
        let decoded = try JSONDecoder().decode(PracticeTableState.self, from: Data(json.utf8))
        #expect(!decoded.hidesStyles && !decoded.isStyleHidden(seat: 1) && decoded.revealedSeats.isEmpty)
        var custom = decoded
        #expect(throws: PracticeTableError.invalidState) { try custom.revealStyle(seat: 1) }
    }

    @Test func finishedGameShowsEveryStyle() throws {
        var table = try Self.hiddenTable()
        for _ in 0..<400 where !table.isGameOver {
            if table.street == .finished { try table.nextHand(handID: UUID().uuidString) ; try table.advanceBots(); continue }
            try table.apply(table.legalActions.contains(.check) ? .check : .call, actionID: UUID().uuidString)
            try table.advanceBots()
        }
        #expect(table.isGameOver)
        #expect((1...3).allSatisfy { !table.isStyleHidden(seat: $0) })
    }

    @Test func hiddenKeysAreRejectedBeforeSchema22() throws {
        var state = ProgressState(tableState: try Self.hiddenTable())
        state.saveQuickPlaySnapshot(try #require(state.tableState))
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("gt-hidden-\(UUID().uuidString)").appendingPathComponent("progress.json")
        let store = ProgressionStore(url: url)
        try state.validateQuickPlayArchive()
        try state.tableState?.validate()
        let bytes = try store.exportData(state)
        _ = try store.importData(bytes)
        state.schemaVersion = 21
        let older = try JSONEncoder().encode(state)
        #expect(throws: (any Error).self) { try store.importData(older) }
    }

    @Test func revealKeepsTheArchiveValidBeforeAndAfterTheHandSettles() throws {
        var table = try Self.hiddenTable()
        var state = ProgressState(tableState: table)
        state.saveQuickPlaySnapshot(table)
        while table.street != .finished {
            try table.apply(table.legalActions.contains(.check) ? .check : .call, actionID: "a-\(table.events.count)")
            try table.advanceBots()
        }
        state.tableState = table; state.saveQuickPlaySnapshot(table)
        try table.revealStyle(seat: 1)
        state.tableState = table; state.refreshQuickPlaySnapshot(table)
        try state.validateQuickPlayArchive()
        let settled = table
        try table.nextHand(handID: "next"); try table.advanceBots()
        try table.revealStyle(seat: 3)
        state.captureQuickPlay(settled)
        state.tableState = table; state.saveQuickPlaySnapshot(table)
        try state.validateQuickPlayArchive()
        #expect(table.revealedSeats == [1, 3])
    }
}
